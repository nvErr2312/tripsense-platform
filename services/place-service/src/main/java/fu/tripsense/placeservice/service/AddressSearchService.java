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
import java.util.regex.Pattern;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.web.client.RestClient;
import org.springframework.web.client.RestClientException;

/**
 * Finds addresses (house number and street, or a named place) through MapVina so a trip member can
 * put a meeting flag exactly where they mean. Only the typed text and, optionally, a point to bias
 * the results reach MapVina; the key and the coordinates are never logged.
 */
@Service
public class AddressSearchService {
  public static final int MIN_QUERY_LENGTH = 3;
  public static final int MAX_QUERY_LENGTH = 120;
  public static final int MAX_SUGGESTIONS = 6;

  private static final int MAX_RESPONSE_BYTES = 262144;
  private static final Pattern PLACE_ID = Pattern.compile("[A-Za-z0-9:_.\\-]{1,160}");
  private static final ObjectMapper MAPPER = new ObjectMapper();

  /** One result of typing; resolve it with {@link #resolve(String)} to get its coordinates. */
  public record Suggestion(String placeId, String title, String address) {}

  public record ResolvedAddress(
      String placeId, String title, String address, double lat, double lng) {}

  private final RestClient client;
  private final ApiKeyPoolService keyPool;
  private final MapVinaProperties properties;

  public AddressSearchService(
      @Qualifier("mapVinaRestClient") RestClient client,
      ApiKeyPoolService keyPool,
      MapVinaProperties properties) {
    this.client = client;
    this.keyPool = keyPool;
    this.properties = properties;
  }

  public List<Suggestion> suggest(String query, Double lat, Double lng) {
    String text = cleanQuery(query);
    if ((lat == null) != (lng == null)) {
      throw invalid("INVALID_COORDINATES", "Latitude and longitude must be given together");
    }
    if (lat != null) {
      requireCoordinates(lat, lng);
    }
    String key = apiKey();
    JsonNode body =
        fetch(
            builder -> {
              builder
                  .path("/api/v2/place/autocomplete/json")
                  .queryParam("input", text)
                  .queryParam("new_admin", true)
                  .queryParam("key", key);
              if (lat != null) {
                builder.queryParam("location", String.format(Locale.ROOT, "%.6f,%.6f", lat, lng));
              }
              return builder.build();
            });
    String status = body.path("status").asText();
    if ("ZERO_RESULTS".equals(status)) {
      return List.of();
    }
    if (!"OK".equals(status) || !body.path("predictions").isArray()) {
      throw unavailable();
    }
    List<Suggestion> result = new ArrayList<>();
    for (JsonNode prediction : body.path("predictions")) {
      String placeId = prediction.path("place_id").asText("");
      String description = prediction.path("description").asText("").trim();
      if (!PLACE_ID.matcher(placeId).matches() || description.isEmpty()) {
        continue;
      }
      String main = prediction.path("structured_formatting").path("main_text").asText("").trim();
      result.add(new Suggestion(placeId, main.isEmpty() ? firstPart(description) : main, description));
      if (result.size() == MAX_SUGGESTIONS) {
        break;
      }
    }
    return result;
  }

  public ResolvedAddress resolve(String placeId) {
    if (placeId == null || !PLACE_ID.matcher(placeId).matches()) {
      throw invalid("INVALID_PLACE_ID", "Invalid place id");
    }
    String key = apiKey();
    JsonNode body =
        fetch(
            builder ->
                builder
                    .path("/api/v2/place/details/json")
                    .queryParam("place_id", placeId)
                    .queryParam("new_admin", true)
                    .queryParam("key", key)
                    .build());
    String status = body.path("status").asText();
    if ("NOT_FOUND".equals(status) || "ZERO_RESULTS".equals(status)) {
      throw new PlaceActionException(HttpStatus.NOT_FOUND, "ADDRESS_NOT_FOUND", "Address not found");
    }
    JsonNode result = body.path("result");
    JsonNode location = result.path("geometry").path("location");
    if (!"OK".equals(status) || !location.path("lat").isNumber() || !location.path("lng").isNumber()) {
      throw unavailable();
    }
    double lat = location.path("lat").asDouble();
    double lng = location.path("lng").asDouble();
    if (!Double.isFinite(lat) || !Double.isFinite(lng) || Math.abs(lat) > 90 || Math.abs(lng) > 180) {
      throw unavailable();
    }
    String address = result.path("formatted_address").asText("").trim();
    String name = result.path("name").asText("").trim();
    return new ResolvedAddress(
        placeId,
        name.isEmpty() ? firstPart(address) : name,
        address.isEmpty() ? name : address,
        lat,
        lng);
  }

  private JsonNode fetch(java.util.function.Function<org.springframework.web.util.UriBuilder, java.net.URI> uri) {
    try {
      return client
          .get()
          .uri(uri)
          .exchange(
              (request, upstream) -> {
                if (upstream.getStatusCode().value() == 429) {
                  throw new PlaceActionException(
                      HttpStatus.TOO_MANY_REQUESTS,
                      "MAPVINA_RATE_LIMITED",
                      "Address lookup rate limited");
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
  }

  private static String cleanQuery(String query) {
    String text = query == null ? "" : query.replaceAll("\\p{Cntrl}", " ").trim().replaceAll("\\s+", " ");
    // Spaces do not count: "a b" is not enough to search for.
    if (text.replace(" ", "").length() < MIN_QUERY_LENGTH || text.length() > MAX_QUERY_LENGTH) {
      throw invalid(
          "INVALID_QUERY",
          "Query must be between " + MIN_QUERY_LENGTH + " and " + MAX_QUERY_LENGTH + " characters");
    }
    return text;
  }

  private static String firstPart(String address) {
    int comma = address.indexOf(',');
    return (comma > 0 ? address.substring(0, comma) : address).trim();
  }

  private static void requireCoordinates(Double lat, Double lng) {
    if (lat.isNaN() || lng.isNaN() || lat.isInfinite() || lng.isInfinite()
        || Math.abs(lat) > 90 || Math.abs(lng) > 180) {
      throw invalid("INVALID_COORDINATES", "Invalid coordinates");
    }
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

  private static PlaceActionException invalid(String code, String message) {
    return new PlaceActionException(HttpStatus.BAD_REQUEST, code, message);
  }

  private static PlaceActionException unavailable() {
    return new PlaceActionException(
        HttpStatus.SERVICE_UNAVAILABLE, "MAPVINA_UNAVAILABLE", "Address lookup unavailable");
  }
}
