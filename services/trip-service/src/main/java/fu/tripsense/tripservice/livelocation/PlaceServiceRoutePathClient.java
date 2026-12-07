package fu.tripsense.tripservice.livelocation;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import fu.tripsense.tripservice.livelocation.RouteMatrixClient.LatLng;
import java.util.List;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;
import org.springframework.web.client.HttpClientErrorException;
import org.springframework.web.client.RestClient;

/**
 * Calls the internal route endpoint of {@code place-service}, which owns the MapVina key. The
 * shared {@link RestClient.Builder} already limits connect to 2 s and read to 3 s.
 */
@Component
public class PlaceServiceRoutePathClient implements RoutePathClient {

  private static final int MAX_PATH_POINTS = 80;

  private final RestClient client;

  public PlaceServiceRoutePathClient(
      RestClient.Builder builder,
      @Value("${place-service.url:http://place-service:8082}") String placeServiceUrl) {
    this.client = builder.baseUrl(placeServiceUrl).build();
  }

  private record Request(String profile, LatLng origin, LatLng destination, Integer headingDeg) {}

  @JsonIgnoreProperties(ignoreUnknown = true)
  private record Data(Double distanceM, Double durationS, List<List<Double>> path) {}

  @JsonIgnoreProperties(ignoreUnknown = true)
  private record Envelope(boolean success, Data data) {}

  @Override
  public RoutePath route(String profile, LatLng origin, LatLng destination, Integer headingDeg) {
    Envelope response;
    try {
      response =
          client
              .post()
              .uri("/api/places/internal/route")
              .body(new Request(profile, origin, destination, headingDeg))
              .retrieve()
              .body(Envelope.class);
    } catch (HttpClientErrorException e) {
      if (e.getStatusCode().isSameCodeAs(HttpStatus.UNPROCESSABLE_ENTITY)) {
        return null;
      }
      throw e;
    }
    if (response == null || !response.success() || response.data() == null) {
      throw new IllegalStateException("Route service returned an unusable answer");
    }
    Data data = response.data();
    if (data.distanceM() == null
        || data.durationS() == null
        || !Double.isFinite(data.distanceM())
        || !Double.isFinite(data.durationS())
        || data.distanceM() < 0
        || data.durationS() < 0
        || data.path() == null
        || data.path().size() < 2
        || data.path().size() > MAX_PATH_POINTS) {
      throw new IllegalStateException("Route service returned an unusable answer");
    }
    for (List<Double> point : data.path()) {
      if (point == null
          || point.size() != 2
          || point.get(0) == null
          || point.get(1) == null
          || !Double.isFinite(point.get(0))
          || !Double.isFinite(point.get(1))
          || Math.abs(point.get(1)) > 90
          || Math.abs(point.get(0)) > 180) {
        throw new IllegalStateException("Route service returned an unusable answer");
      }
    }
    return new RoutePath(data.distanceM(), data.durationS(), data.path());
  }
}
