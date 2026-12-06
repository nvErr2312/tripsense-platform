package fu.tripsense.tripservice.livelocation;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import java.util.List;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;
import org.springframework.web.client.RestClient;

/**
 * Calls the internal route-matrix endpoint of {@code place-service}, which owns the MapVina key.
 * The shared {@link RestClient.Builder} already limits connect to 2 s and read to 3 s.
 */
@Component
public class PlaceServiceRouteMatrixClient implements RouteMatrixClient {

  private final RestClient client;

  public PlaceServiceRouteMatrixClient(
      RestClient.Builder builder,
      @Value("${place-service.url:http://place-service:8082}") String placeServiceUrl) {
    this.client = builder.baseUrl(placeServiceUrl).build();
  }

  private record Request(String profile, List<LatLng> sources, LatLng destination) {}

  @JsonIgnoreProperties(ignoreUnknown = true)
  private record Envelope(boolean success, RouteMatrix data) {}

  @Override
  public RouteMatrix compute(String profile, List<LatLng> sources, LatLng destination) {
    Envelope response =
        client
            .post()
            .uri("/api/places/internal/route-matrix")
            .body(new Request(profile, sources, destination))
            .retrieve()
            .body(Envelope.class);
    if (response == null
        || !response.success()
        || response.data() == null
        || response.data().distancesM() == null
        || response.data().durationsS() == null
        || response.data().distancesM().size() != sources.size()
        || response.data().durationsS().size() != sources.size()) {
      throw new IllegalStateException("Route service returned an unusable answer");
    }
    return response.data();
  }
}
