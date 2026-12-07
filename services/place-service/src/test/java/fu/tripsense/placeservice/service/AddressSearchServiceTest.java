package fu.tripsense.placeservice.service;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.client.match.MockRestRequestMatchers.method;
import static org.springframework.test.web.client.match.MockRestRequestMatchers.queryParam;
import static org.springframework.test.web.client.match.MockRestRequestMatchers.requestTo;
import static org.springframework.test.web.client.response.MockRestResponseCreators.withServerError;
import static org.springframework.test.web.client.response.MockRestResponseCreators.withStatus;
import static org.springframework.test.web.client.response.MockRestResponseCreators.withSuccess;

import fu.tripsense.placeservice.domain.model.ApiKeyPoolItem;
import fu.tripsense.placeservice.domain.model.ApiKeyProvider;
import fu.tripsense.placeservice.domain.model.ApiKeyStatus;
import fu.tripsense.placeservice.exception.PlaceActionException;
import fu.tripsense.placeservice.providers.mapvina.config.MapVinaProperties;
import java.util.List;
import java.util.Optional;
import org.hamcrest.Matchers;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpMethod;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.test.web.client.MockRestServiceServer;
import org.springframework.web.client.RestClient;

class AddressSearchServiceTest {
  private final ApiKeyPoolService keyPool = mock(ApiKeyPoolService.class);
  private final MapVinaProperties properties = new MapVinaProperties();
  private AddressSearchService service;
  private MockRestServiceServer server;

  private static final String PLACE_ID = "1:address:13bf30cc-9729-5ea9-8a56-36a77337e7bd";

  @BeforeEach
  void setUp() {
    RestClient.Builder builder = RestClient.builder().baseUrl("https://maps.mapvina.com");
    server = MockRestServiceServer.bindTo(builder).build();
    service = new AddressSearchService(builder.build(), keyPool, properties);
    when(keyPool.getActiveKey(ApiKeyProvider.MAPVINA)).thenReturn("server-key");
  }

  private static String autocomplete(String... predictions) {
    return "{\"status\":\"OK\",\"predictions\":[" + String.join(",", predictions) + "]}";
  }

  private static String prediction(String id, String description, String main) {
    return "{\"place_id\":\""
        + id
        + "\",\"description\":\""
        + description
        + "\",\"structured_formatting\":{\"main_text\":\""
        + main
        + "\"}}";
  }

  @Test
  void suggestsAddressesWithTheirStreetNumber() {
    server
        .expect(requestTo(Matchers.startsWith("https://maps.mapvina.com/api/v2/place/autocomplete/json")))
        .andExpect(method(HttpMethod.GET))
        // Typed text is sent UTF-8 percent-encoded, spaces squeezed to one.
        .andExpect(
            requestTo(
                Matchers.containsString(
                    "input=54%20Nguy%E1%BB%85n%20L%C6%B0%C6%A1ng%20B%E1%BA%B1ng&")))
        .andExpect(queryParam("new_admin", "true"))
        .andExpect(queryParam("key", "server-key"))
        .andRespond(
            withSuccess(
                autocomplete(
                    prediction(
                        PLACE_ID,
                        "54 Đường Nguyễn Lương Bằng, Phường Hòa Khánh Bắc, Thành phố Đà Nẵng",
                        "54 Đường Nguyễn Lương Bằng")),
                MediaType.APPLICATION_JSON));

    List<AddressSearchService.Suggestion> result = service.suggest("  54   Nguyễn Lương Bằng ", null, null);

    assertThat(result).hasSize(1);
    assertThat(result.get(0).placeId()).isEqualTo(PLACE_ID);
    assertThat(result.get(0).title()).isEqualTo("54 Đường Nguyễn Lương Bằng");
    assertThat(result.get(0).address()).startsWith("54 Đường Nguyễn Lương Bằng, Phường");
    server.verify();
  }

  @Test
  void biasesTheResultsTowardsAPointWhenGiven() {
    server
        .expect(requestTo(Matchers.anything()))
        .andExpect(queryParam("location", "16.067800,108.220800"))
        .andRespond(withSuccess(autocomplete(), MediaType.APPLICATION_JSON));
    assertThat(service.suggest("chợ hàn", 16.0678, 108.2208)).isEmpty();
    server.verify();
  }

  @Test
  void keepsAtMostSixAndSkipsEntriesItCannotUse() {
    String[] items = new String[9];
    for (int i = 0; i < items.length; i++) {
      items[i] = prediction("1:address:id" + i, "Địa chỉ " + i + ", Đà Nẵng", "Địa chỉ " + i);
    }
    items[0] = prediction("bad id with spaces", "Bad, Đà Nẵng", "Bad");
    items[1] = prediction("1:address:empty", "", "");
    server
        .expect(requestTo(Matchers.anything()))
        .andRespond(withSuccess(autocomplete(items), MediaType.APPLICATION_JSON));

    List<AddressSearchService.Suggestion> result = service.suggest("địa chỉ", null, null);

    assertThat(result).hasSize(AddressSearchService.MAX_SUGGESTIONS);
    assertThat(result).noneMatch(s -> s.placeId().contains(" ") || s.placeId().endsWith("empty"));
  }

  @Test
  void aMissingMainTextFallsBackToTheFirstPartOfTheAddress() {
    server
        .expect(requestTo(Matchers.anything()))
        .andRespond(
            withSuccess(
                "{\"status\":\"OK\",\"predictions\":[{\"place_id\":\"1:address:a\",\"description\":\"12 Hải Phòng, Đà Nẵng\"}]}",
                MediaType.APPLICATION_JSON));
    assertThat(service.suggest("hải phòng", null, null).get(0).title()).isEqualTo("12 Hải Phòng");
  }

  @Test
  void noMatchesIsAnEmptyList() {
    server
        .expect(requestTo(Matchers.anything()))
        .andRespond(withSuccess("{\"status\":\"ZERO_RESULTS\",\"predictions\":[]}", MediaType.APPLICATION_JSON));
    assertThat(service.suggest("zzzzzz", null, null)).isEmpty();
  }

  @Test
  void resolvesASuggestionToExactCoordinates() {
    server
        .expect(requestTo(Matchers.startsWith("https://maps.mapvina.com/api/v2/place/details/json")))
        .andExpect(queryParam("place_id", PLACE_ID))
        .andExpect(queryParam("key", "server-key"))
        .andRespond(
            withSuccess(
                """
                {"status":"OK","result":{"name":"54 Đường Nguyễn Lương Bằng",
                 "formatted_address":"54 Đường Nguyễn Lương Bằng, Phường Hòa Khánh Bắc, Thành phố Đà Nẵng",
                 "geometry":{"location":{"lat":16.07358,"lng":108.15013}}}}
                """,
                MediaType.APPLICATION_JSON));

    AddressSearchService.ResolvedAddress result = service.resolve(PLACE_ID);

    assertThat(result.lat()).isEqualTo(16.07358);
    assertThat(result.lng()).isEqualTo(108.15013);
    assertThat(result.title()).isEqualTo("54 Đường Nguyễn Lương Bằng");
    assertThat(result.address()).contains("Hòa Khánh Bắc");
    server.verify();
  }

  @Test
  void anUnknownOrBrokenPlaceIsReportedSafely() {
    server
        .expect(requestTo(Matchers.anything()))
        .andRespond(withSuccess("{\"status\":\"NOT_FOUND\"}", MediaType.APPLICATION_JSON));
    assertCode(() -> service.resolve(PLACE_ID), "ADDRESS_NOT_FOUND", HttpStatus.NOT_FOUND);

    server.reset();
    server
        .expect(requestTo(Matchers.anything()))
        .andRespond(
            withSuccess(
                "{\"status\":\"OK\",\"result\":{\"geometry\":{\"location\":{\"lat\":999,\"lng\":108}}}}",
                MediaType.APPLICATION_JSON));
    assertCode(() -> service.resolve(PLACE_ID), "MAPVINA_UNAVAILABLE", HttpStatus.SERVICE_UNAVAILABLE);

    server.reset();
    server
        .expect(requestTo(Matchers.anything()))
        .andRespond(withSuccess("{\"status\":\"OK\",\"result\":{}}", MediaType.APPLICATION_JSON));
    assertCode(() -> service.resolve(PLACE_ID), "MAPVINA_UNAVAILABLE", HttpStatus.SERVICE_UNAVAILABLE);
  }

  @Test
  void providerFailuresAreMappedToSafeErrorsThatNeverCarryTheKey() {
    server.expect(requestTo(Matchers.anything())).andRespond(withServerError());
    assertThatThrownBy(() -> service.suggest("đà nẵng", null, null))
        .isInstanceOfSatisfying(
            PlaceActionException.class,
            e -> {
              assertThat(e.code()).isEqualTo("MAPVINA_UNAVAILABLE");
              assertThat(String.valueOf(e.getMessage())).doesNotContain("server-key");
            });

    server.reset();
    server.expect(requestTo(Matchers.anything())).andRespond(withStatus(HttpStatus.TOO_MANY_REQUESTS));
    assertCode(() -> service.suggest("đà nẵng", null, null), "MAPVINA_RATE_LIMITED", HttpStatus.TOO_MANY_REQUESTS);

    server.reset();
    server
        .expect(requestTo(Matchers.anything()))
        .andRespond(withSuccess("{\"status\":\"REQUEST_DENIED\"}", MediaType.APPLICATION_JSON));
    assertCode(() -> service.suggest("đà nẵng", null, null), "MAPVINA_UNAVAILABLE", HttpStatus.SERVICE_UNAVAILABLE);
  }

  @Test
  void withoutAnyKeyItIsUnavailable() {
    when(keyPool.getActiveKey(ApiKeyProvider.MAPVINA)).thenReturn(null);
    when(keyPool.listKeys(ApiKeyProvider.MAPVINA)).thenReturn(List.of());
    assertCode(() -> service.suggest("đà nẵng", null, null), "MAPVINA_UNAVAILABLE", HttpStatus.SERVICE_UNAVAILABLE);
  }

  @Test
  void rejectsBadInputBeforeCallingMapVina() {
    assertCode(() -> service.suggest(null, null, null), "INVALID_QUERY", HttpStatus.BAD_REQUEST);
    assertCode(() -> service.suggest("ab", null, null), "INVALID_QUERY", HttpStatus.BAD_REQUEST);
    assertCode(() -> service.suggest("   a   b   ", null, null), "INVALID_QUERY", HttpStatus.BAD_REQUEST);
    assertCode(() -> service.suggest("x".repeat(121), null, null), "INVALID_QUERY", HttpStatus.BAD_REQUEST);
    assertCode(() -> service.suggest("đà nẵng", 16.0, null), "INVALID_COORDINATES", HttpStatus.BAD_REQUEST);
    assertCode(() -> service.suggest("đà nẵng", 91.0, 108.0), "INVALID_COORDINATES", HttpStatus.BAD_REQUEST);
    assertCode(() -> service.suggest("đà nẵng", Double.NaN, 108.0), "INVALID_COORDINATES", HttpStatus.BAD_REQUEST);
    assertCode(() -> service.resolve(null), "INVALID_PLACE_ID", HttpStatus.BAD_REQUEST);
    assertCode(() -> service.resolve("has space"), "INVALID_PLACE_ID", HttpStatus.BAD_REQUEST);
    assertCode(() -> service.resolve("../../etc/passwd"), "INVALID_PLACE_ID", HttpStatus.BAD_REQUEST);
    assertCode(() -> service.resolve("a?key=other"), "INVALID_PLACE_ID", HttpStatus.BAD_REQUEST);
    server.verify();
  }

  @Test
  void rotatesKeyAndRetriesOnceOnRateLimit_andRecordsSuccess() {
    ApiKeyPoolItem standby =
        ApiKeyPoolItem.builder()
            .id("vina-2")
            .provider(ApiKeyProvider.MAPVINA)
            .rawKey("backup-key")
            .maskedKey("backup...key")
            .status(ApiKeyStatus.ACTIVE)
            .build();
    when(keyPool.markExhaustedAndRotate(
            eq(ApiKeyProvider.MAPVINA), eq("server-key"), eq(ApiKeyStatus.EXHAUSTED), anyString()))
        .thenReturn(Optional.of(standby));

    server
        .expect(queryParam("key", "server-key"))
        .andRespond(withStatus(HttpStatus.TOO_MANY_REQUESTS));
    server
        .expect(queryParam("key", "backup-key"))
        .andRespond(
            withSuccess(
                autocomplete(prediction(PLACE_ID, "12 Hải Phòng, Đà Nẵng", "12 Hải Phòng")),
                MediaType.APPLICATION_JSON));

    List<AddressSearchService.Suggestion> result = service.suggest("hải phòng", null, null);

    assertThat(result).hasSize(1);
    assertThat(result.get(0).title()).isEqualTo("12 Hải Phòng");
    verify(keyPool).recordSuccess(ApiKeyProvider.MAPVINA, "backup-key");
    server.verify();
  }

  private static void assertCode(Runnable call, String code, HttpStatus status) {
    assertThatThrownBy(call::run)
        .isInstanceOfSatisfying(
            PlaceActionException.class,
            e -> {
              assertThat(e.code()).isEqualTo(code);
              assertThat(e.status()).isEqualTo(status);
            });
  }
}
