package fu.tripsense.placeservice.service;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import fu.tripsense.placeservice.domain.model.ApiKeyProvider;
import fu.tripsense.placeservice.exception.PlaceActionException;
import fu.tripsense.placeservice.providers.mapvina.config.MapVinaProperties;
import java.io.IOException;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.util.Set;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.web.client.RestClient;
import org.springframework.web.client.RestClientException;

/**
 * Road distance and travel time from several points to one destination, through the MapVina
 * Distance Matrix API. Only coordinates reach MapVina; coordinates and the key are never logged.
 */
@Service
public class RouteMatrixService {
  public static final int MAX_SOURCES = 20;
  private static final Set<String> PROFILES = Set.of("walk", "moto", "car");
  private static final int MAX_RESPONSE_BYTES = 262144;
  private static final ObjectMapper MAPPER = new ObjectMapper();

  public record Point(Double lat, Double lng) {}

  /** One entry per source, in order; a value is null when that point cannot be routed. */
  public record Result(List<Double> distancesM, List<Double> durationsS) {}

  private final RestClient client;
  private final ApiKeyPoolService keyPool;
  private final MapVinaProperties properties;

  public RouteMatrixService(
      @Qualifier("mapVinaRestClient") RestClient client,
      ApiKeyPoolService keyPool,
      MapVinaProperties properties) {
    this.client = client;
    this.keyPool = keyPool;
    this.properties = properties;
  }

  public Result compute(String profile, List<Point> sources, Point destination) {
    String mode = profile == null ? "" : profile.trim().toLowerCase(Locale.ROOT);
    if (!PROFILES.contains(mode)) {
      throw invalid("INVALID_PROFILE", "Profile must be walk, moto or car");
    }
    if (sources == null || sources.isEmpty() || sources.size() > MAX_SOURCES) {
      throw invalid("INVALID_SOURCES", "Between 1 and " + MAX_SOURCES + " sources are required");
    }
    if (destination == null) {
      throw invalid("INVALID_COORDINATES", "Invalid coordinates");
    }
    List<Point> all = new ArrayList<>(sources);
    all.add(destination);
    StringBuilder coordinates = new StringBuilder();
    for (Point point : all) {
      requireValid(point);
      if (coordinates.length() > 0) {
        coordinates.append(';');
      }
      coordinates.append(String.format(Locale.ROOT, "%.6f,%.6f", point.lng(), point.lat()));
    }
    StringBuilder sourceIndexes = new StringBuilder();
    for (int i = 0; i < sources.size(); i++) {
      if (i > 0) {
        sourceIndexes.append(';');
      }
      sourceIndexes.append(i);
    }

    String key = apiKey();
    JsonNode body;
    try {
      body =
          client
              .get()
              .uri(
                  builder ->
                      builder
                          .path("/distance-matrix/v1/" + mode + "/" + coordinates)
                          .queryParam("sources", sourceIndexes)
                          .queryParam("destinations", sources.size())
                          .queryParam("annotations", "distance,duration")
                          .queryParam("key", key)
                          .build())
              .exchange(
                  (request, upstream) -> {
                    if (upstream.getStatusCode().value() == 429) {
                      throw new PlaceActionException(
                          HttpStatus.TOO_MANY_REQUESTS,
                          "MAPVINA_RATE_LIMITED",
                          "Route lookup rate limited");
                    }
                    if (!upstream.getStatusCode().is2xxSuccessful()) {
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
    return parse(body, sources.size());
  }

  private Result parse(JsonNode body, int count) {
    if (body == null || !"Ok".equals(body.path("code").asText())) {
      throw unavailable();
    }
    JsonNode distances = body.path("distances");
    JsonNode durations = body.path("durations");
    if (!distances.isArray()
        || !durations.isArray()
        || distances.size() != count
        || durations.size() != count) {
      throw unavailable();
    }
    List<Double> distanceValues = new ArrayList<>(count);
    List<Double> durationValues = new ArrayList<>(count);
    for (int i = 0; i < count; i++) {
      Double distance = number(distances.get(i));
      Double duration = number(durations.get(i));
      // A point is usable only if both numbers exist; otherwise the caller falls back for it.
      boolean usable = distance != null && duration != null;
      distanceValues.add(usable ? Math.round(distance * 10.0) / 10.0 : null);
      durationValues.add(usable ? Math.round(duration * 10.0) / 10.0 : null);
    }
    return new Result(distanceValues, durationValues);
  }

  private static Double number(JsonNode row) {
    if (row == null || !row.isArray() || row.isEmpty()) {
      return null;
    }
    JsonNode cell = row.get(0);
    if (cell == null || !cell.isNumber()) {
      return null;
    }
    double value = cell.asDouble();
    return Double.isFinite(value) && value >= 0 ? value : null;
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
