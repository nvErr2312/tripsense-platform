package fu.tripsense.placeservice.service;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import fu.tripsense.placeservice.domain.model.ApiKeyProvider;
import fu.tripsense.placeservice.exception.PlaceActionException;
import fu.tripsense.placeservice.providers.mapvina.config.MapVinaProperties;
import fu.tripsense.placeservice.service.RouteMatrixService.Point;
import java.io.IOException;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.util.Optional;
import java.util.Set;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.web.client.RestClient;
import org.springframework.web.client.RestClientException;

/**
 * The road route (its shape, distance and time) from one point to another, through the MapVina
 * Routing API. Only coordinates reach MapVina; coordinates and the key are never logged.
 *
 * <p>The route kept is the fastest one; when another route is within {@link #TIE_RATIO} of that
 * time, the shorter of the two in metres wins.
 */
@Service
public class RouteDirectionsService {
  public static final int MAX_PATH_POINTS = 80;
  /** Routes whose time is within this share of the fastest count as equally fast. */
  static final double TIE_RATIO = 0.05;

  private static final Set<String> PROFILES = Set.of("walk", "moto", "car");
  /** How far from the traveler's heading the first road may point. */
  private static final int HEADING_RANGE_DEG = 60;

  private static final int MAX_RESPONSE_BYTES = 1_048_576;
  private static final ObjectMapper MAPPER = new ObjectMapper();

  /** {@code path} is a list of {@code [lng, lat]} pairs, at most {@link #MAX_PATH_POINTS}. */
  public record Result(
      double distanceM, double durationS, List<List<Double>> path, int alternativesConsidered) {}

  private record Candidate(double distanceM, double durationS, List<double[]> points) {}

  private final RestClient client;
  private final ApiKeyPoolService keyPool;
  private final MapVinaProperties properties;

  public RouteDirectionsService(
      @Qualifier("mapVinaRestClient") RestClient client,
      ApiKeyPoolService keyPool,
      MapVinaProperties properties) {
    this.client = client;
    this.keyPool = keyPool;
    this.properties = properties;
  }

  public Result route(String profile, Point origin, Point destination) {
    return route(profile, origin, destination, null);
  }

  /**
   * @param headingDeg the way the traveler is moving (0-359), or null. When no road fits that
   *     heading the route is asked for again without it.
   */
  public Result route(String profile, Point origin, Point destination, Integer headingDeg) {
    String mode = profile == null ? "" : profile.trim().toLowerCase(Locale.ROOT);
    if (!PROFILES.contains(mode)) {
      throw invalid("INVALID_PROFILE", "Profile must be walk, moto or car");
    }
    requireValid(origin);
    requireValid(destination);
    String coordinates =
        String.format(
            Locale.ROOT,
            "%.6f,%.6f;%.6f,%.6f",
            origin.lng(),
            origin.lat(),
            destination.lng(),
            destination.lat());

    String key = apiKey();
    if (headingDeg != null && headingDeg >= 0 && headingDeg < 360) {
      try {
        return fetch(mode, coordinates, key, headingDeg + "," + HEADING_RANGE_DEG + ";");
      } catch (PlaceActionException failure) {
        if (!"NO_ROUTE".equals(failure.code())) {
          throw failure;
        }
      }
    }
    return fetch(mode, coordinates, key, null);
  }

  private Result fetch(String mode, String coordinates, String key, String bearings) {
    JsonNode body;
    try {
      body =
          client
              .get()
              .uri(
                  builder ->
                      builder
                          .path("/route/v1/" + mode + "/" + coordinates)
                          .queryParam("overview", "full")
                          .queryParam("geometries", "geojson")
                          .queryParam("alternatives", "true")
                          .queryParam("steps", "false")
                          .queryParam("key", key)
                          .queryParamIfPresent("bearings", Optional.ofNullable(bearings))
                          .build())
              .exchange(
                  (request, upstream) -> {
                    if (upstream.getStatusCode().value() == 429) {
                      throw new PlaceActionException(
                          HttpStatus.TOO_MANY_REQUESTS,
                          "MAPVINA_RATE_LIMITED",
                          "Route lookup rate limited");
                    }
                    // OSRM answers "no road here" with 400 and a code in the body.
                    if (!upstream.getStatusCode().is2xxSuccessful()
                        && upstream.getStatusCode().value() != 400) {
                      throw unavailable();
                    }
                    try {
                      byte[] bytes = upstream.getBody().readNBytes(MAX_RESPONSE_BYTES + 1);
                      if (bytes.length > MAX_RESPONSE_BYTES) {
                        throw unavailable();
                      }
                      return MAPPER.readTree(bytes);
                    } catch (IOException invalid) {
                      throw unavailable();
                    }
                  });
    } catch (PlaceActionException expected) {
      throw expected;
    } catch (RestClientException providerFailure) {
      throw unavailable();
    }
    return parse(body);
  }

  private Result parse(JsonNode body) {
    if (body == null) {
      throw unavailable();
    }
    String code = body.path("code").asText();
    if ("NoRoute".equals(code) || "NoSegment".equals(code)) {
      throw new PlaceActionException(
          HttpStatus.UNPROCESSABLE_ENTITY, "NO_ROUTE", "No road route between these points");
    }
    if (!"Ok".equals(code) || !body.path("routes").isArray()) {
      throw unavailable();
    }
    List<Candidate> candidates = new ArrayList<>();
    for (JsonNode route : body.path("routes")) {
      Candidate candidate = candidate(route);
      if (candidate != null) {
        candidates.add(candidate);
      }
    }
    if (candidates.isEmpty()) {
      throw unavailable();
    }
    Candidate best = choose(candidates);
    List<double[]> reduced = simplify(best.points(), MAX_PATH_POINTS);
    List<List<Double>> path = new ArrayList<>(reduced.size());
    for (double[] point : reduced) {
      path.add(List.of(round5(point[0]), round5(point[1])));
    }
    return new Result(
        Math.round(best.distanceM() * 10.0) / 10.0,
        Math.round(best.durationS() * 10.0) / 10.0,
        path,
        candidates.size());
  }

  private static Candidate candidate(JsonNode route) {
    JsonNode distance = route.path("distance");
    JsonNode duration = route.path("duration");
    JsonNode coordinates = route.path("geometry").path("coordinates");
    if (!distance.isNumber()
        || !duration.isNumber()
        || !coordinates.isArray()
        || coordinates.size() < 2) {
      return null;
    }
    double meters = distance.asDouble();
    double seconds = duration.asDouble();
    if (!Double.isFinite(meters) || !Double.isFinite(seconds) || meters < 0 || seconds < 0) {
      return null;
    }
    List<double[]> points = new ArrayList<>(coordinates.size());
    for (JsonNode pair : coordinates) {
      if (!pair.isArray() || pair.size() < 2 || !pair.get(0).isNumber() || !pair.get(1).isNumber()) {
        return null;
      }
      double lng = pair.get(0).asDouble();
      double lat = pair.get(1).asDouble();
      if (!Double.isFinite(lng) || !Double.isFinite(lat) || Math.abs(lat) > 90 || Math.abs(lng) > 180) {
        return null;
      }
      points.add(new double[] {lng, lat});
    }
    return new Candidate(meters, seconds, points);
  }

  /** Fastest route; among routes within {@link #TIE_RATIO} of it, the shortest in metres. */
  static Candidate choose(List<Candidate> candidates) {
    double fastest = Double.MAX_VALUE;
    for (Candidate candidate : candidates) {
      fastest = Math.min(fastest, candidate.durationS());
    }
    Candidate best = null;
    for (Candidate candidate : candidates) {
      if (candidate.durationS() > fastest * (1.0 + TIE_RATIO)) {
        continue;
      }
      if (best == null
          || candidate.distanceM() < best.distanceM()
          || (candidate.distanceM() == best.distanceM() && candidate.durationS() < best.durationS())) {
        best = candidate;
      }
    }
    return best;
  }

  /** Douglas-Peucker, widening the tolerance until at most {@code limit} points are left. */
  static List<double[]> simplify(List<double[]> points, int limit) {
    if (points.size() <= limit) {
      return points;
    }
    double tolerance = 1e-6;
    List<double[]> reduced = points;
    while (reduced.size() > limit && tolerance < 1.0) {
      reduced = douglasPeucker(points, tolerance);
      tolerance *= 1.6;
    }
    if (reduced.size() > limit) {
      // Last resort so the cap always holds: evenly spaced points, ends included.
      List<double[]> even = new ArrayList<>(limit);
      for (int i = 0; i < limit; i++) {
        even.add(points.get((int) Math.round(i * (points.size() - 1) / (double) (limit - 1))));
      }
      return even;
    }
    return reduced;
  }

  private static List<double[]> douglasPeucker(List<double[]> points, double tolerance) {
    boolean[] keep = new boolean[points.size()];
    keep[0] = true;
    keep[points.size() - 1] = true;
    java.util.ArrayDeque<int[]> stack = new java.util.ArrayDeque<>();
    stack.push(new int[] {0, points.size() - 1});
    while (!stack.isEmpty()) {
      int[] range = stack.pop();
      int first = range[0];
      int last = range[1];
      double farthest = -1;
      int index = -1;
      for (int i = first + 1; i < last; i++) {
        double distance = distanceToSegment(points.get(i), points.get(first), points.get(last));
        if (distance > farthest) {
          farthest = distance;
          index = i;
        }
      }
      if (index != -1 && farthest > tolerance) {
        keep[index] = true;
        stack.push(new int[] {first, index});
        stack.push(new int[] {index, last});
      }
    }
    List<double[]> result = new ArrayList<>();
    for (int i = 0; i < points.size(); i++) {
      if (keep[i]) {
        result.add(points.get(i));
      }
    }
    return result;
  }

  private static double distanceToSegment(double[] p, double[] a, double[] b) {
    double dx = b[0] - a[0];
    double dy = b[1] - a[1];
    double lengthSquared = dx * dx + dy * dy;
    double t = lengthSquared == 0 ? 0 : ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / lengthSquared;
    t = Math.max(0, Math.min(1, t));
    double px = a[0] + t * dx;
    double py = a[1] + t * dy;
    return Math.hypot(p[0] - px, p[1] - py);
  }

  private static double round5(double value) {
    return Math.round(value * 100000.0) / 100000.0;
  }

  private String apiKey() {
    String active = keyPool.getActiveKey(ApiKeyProvider.MAPVINA);
    String key =
        active == null && keyPool.listKeys(ApiKeyProvider.MAPVINA).isEmpty()
            ? properties.getApiKey()
            : active;
    if (key == null || key.isBlank()) {
      throw unavailable();
    }
    return key;
  }

  private static void requireValid(Point point) {
    if (point == null
        || point.lat() == null
        || point.lng() == null
        || !Double.isFinite(point.lat())
        || !Double.isFinite(point.lng())
        || Math.abs(point.lat()) > 90
        || Math.abs(point.lng()) > 180) {
      throw invalid("INVALID_COORDINATES", "Invalid coordinates");
    }
  }

  private static PlaceActionException invalid(String code, String message) {
    return new PlaceActionException(HttpStatus.BAD_REQUEST, code, message);
  }

  private static PlaceActionException unavailable() {
    return new PlaceActionException(
        HttpStatus.SERVICE_UNAVAILABLE, "MAPVINA_UNAVAILABLE", "Route lookup unavailable");
  }
}
