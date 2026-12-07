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
import fu.tripsense.placeservice.service.RouteMatrixService.Point;
import java.util.ArrayList;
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

class RouteMatrixServiceTest {
  private final ApiKeyPoolService keyPool = mock(ApiKeyPoolService.class);
  private final MapVinaProperties properties = new MapVinaProperties();
  private RouteMatrixService service;
  private MockRestServiceServer server;

  private static final Point DESTINATION = new Point(16.0678, 108.2247);
  private static final Point FIRST = new Point(16.0614, 108.2272);
  private static final Point SECOND = new Point(16.0544, 108.2022);

  @BeforeEach
  void setUp() {
    RestClient.Builder builder = RestClient.builder().baseUrl("https://maps.mapvina.com");
    server = MockRestServiceServer.bindTo(builder).build();
    service = new RouteMatrixService(builder.build(), keyPool, properties);
    when(keyPool.getActiveKey(ApiKeyProvider.MAPVINA)).thenReturn("server-key");
  }

  @Test
  void asksForAllSourcesAgainstOneDestinationInOneRequest() {
    server
        .expect(
            requestTo(
                Matchers.startsWith(
                    "https://maps.mapvina.com/distance-matrix/v1/moto/"
                        + "108.227200,16.061400;108.202200,16.054400;108.224700,16.067800")))
        .andExpect(method(HttpMethod.GET))
        .andExpect(queryParam("sources", "0;1"))
        .andExpect(queryParam("destinations", "2"))
        .andExpect(queryParam("annotations", "distance,duration"))
        .andExpect(queryParam("key", "server-key"))
        .andRespond(
            withSuccess(
                """
                {"code":"Ok","distances":[[1500.52],[4200.0]],"durations":[[204.94],[600.0]]}
                """,
                MediaType.APPLICATION_JSON));

    var result = service.compute("moto", List.of(FIRST, SECOND), DESTINATION);

    assertThat(result.distancesM()).containsExactly(1500.5, 4200.0);
    assertThat(result.durationsS()).containsExactly(204.9, 600.0);
    server.verify();
  }

  @Test
  void unroutablePointBecomesNullForThatPointOnly() {
    server
        .expect(requestTo(Matchers.anything()))
        .andRespond(
            withSuccess(
                """
                {"code":"Ok","distances":[[null],[800.0]],"durations":[[null],[120.0]]}
                """,
                MediaType.APPLICATION_JSON));

    var result = service.compute("walk", List.of(FIRST, SECOND), DESTINATION);

    assertThat(result.distancesM()).containsExactly(null, 800.0);
    assertThat(result.durationsS()).containsExactly(null, 120.0);
  }

  @Test
  void aPointWithOnlyOneNumberIsTreatedAsUnroutable() {
    server
        .expect(requestTo(Matchers.anything()))
        .andRespond(
            withSuccess(
                """
                {"code":"Ok","distances":[[500.0]],"durations":[[null]]}
                """,
                MediaType.APPLICATION_JSON));

    var result = service.compute("car", List.of(FIRST), DESTINATION);
    assertThat(result.distancesM()).containsExactly((Double) null);
  }

  @Test
  void usesTheConfiguredKeyWhenThePoolHasNone() {
    when(keyPool.getActiveKey(ApiKeyProvider.MAPVINA)).thenReturn(null);
    when(keyPool.listKeys(ApiKeyProvider.MAPVINA)).thenReturn(List.of());
    properties.setApiKey("fallback-key");
    server
        .expect(queryParam("key", "fallback-key"))
        .andRespond(
            withSuccess(
                """
                {"code":"Ok","distances":[[1.0]],"durations":[[2.0]]}
                """,
                MediaType.APPLICATION_JSON));
    service.compute("walk", List.of(FIRST), DESTINATION);
    server.verify();
  }

  @Test
  void withoutAnyKeyItIsUnavailable() {
    when(keyPool.getActiveKey(ApiKeyProvider.MAPVINA)).thenReturn(null);
    when(keyPool.listKeys(ApiKeyProvider.MAPVINA)).thenReturn(List.of());
    assertThatThrownBy(() -> service.compute("walk", List.of(FIRST), DESTINATION))
        .isInstanceOfSatisfying(
            PlaceActionException.class, e -> assertThat(e.code()).isEqualTo("MAPVINA_UNAVAILABLE"));
  }

  @Test
  void providerFailuresAreMappedToSafeErrors() {
    server.expect(requestTo(Matchers.anything())).andRespond(withServerError());
    assertThatThrownBy(() -> service.compute("walk", List.of(FIRST), DESTINATION))
        .isInstanceOfSatisfying(
            PlaceActionException.class,
            e -> {
              assertThat(e.code()).isEqualTo("MAPVINA_UNAVAILABLE");
              assertThat(e.status()).isEqualTo(HttpStatus.SERVICE_UNAVAILABLE);
            });

    server.reset();
    server.expect(requestTo(Matchers.anything())).andRespond(withStatus(HttpStatus.TOO_MANY_REQUESTS));
    assertThatThrownBy(() -> service.compute("walk", List.of(FIRST), DESTINATION))
        .isInstanceOfSatisfying(
            PlaceActionException.class,
            e -> assertThat(e.code()).isEqualTo("MAPVINA_RATE_LIMITED"));

    server.reset();
    server
        .expect(requestTo(Matchers.anything()))
        .andRespond(withSuccess("{\"code\":\"NoRoute\"}", MediaType.APPLICATION_JSON));
    assertThatThrownBy(() -> service.compute("walk", List.of(FIRST), DESTINATION))
        .isInstanceOfSatisfying(
            PlaceActionException.class, e -> assertThat(e.code()).isEqualTo("MAPVINA_UNAVAILABLE"));

    server.reset();
    server
        .expect(requestTo(Matchers.anything()))
        .andRespond(
            withSuccess(
                "{\"code\":\"Ok\",\"distances\":[[1.0]],\"durations\":[]}", MediaType.APPLICATION_JSON));
    assertThatThrownBy(() -> service.compute("walk", List.of(FIRST), DESTINATION))
        .isInstanceOf(PlaceActionException.class);
  }

  @Test
  void rejectsBadInputBeforeCallingMapVina() {
    List<Point> tooMany = new ArrayList<>();
    for (int i = 0; i < 21; i++) {
      tooMany.add(FIRST);
    }
    assertCode(() -> service.compute("plane", List.of(FIRST), DESTINATION), "INVALID_PROFILE");
    assertCode(() -> service.compute(null, List.of(FIRST), DESTINATION), "INVALID_PROFILE");
    assertCode(() -> service.compute("walk", List.of(), DESTINATION), "INVALID_SOURCES");
    assertCode(() -> service.compute("walk", null, DESTINATION), "INVALID_SOURCES");
    assertCode(() -> service.compute("walk", tooMany, DESTINATION), "INVALID_SOURCES");
    assertCode(() -> service.compute("walk", List.of(FIRST), null), "INVALID_COORDINATES");
    assertCode(
        () -> service.compute("walk", List.of(new Point(91.0, 108.0)), DESTINATION),
        "INVALID_COORDINATES");
    assertCode(
        () -> service.compute("walk", List.of(new Point(16.0, Double.NaN)), DESTINATION),
        "INVALID_COORDINATES");
    assertCode(
        () -> service.compute("walk", List.of(new Point(null, 108.0)), DESTINATION),
        "INVALID_COORDINATES");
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
                "{\"code\":\"Ok\",\"distances\":[[1200.0]],\"durations\":[[180.0]]}",
                MediaType.APPLICATION_JSON));

    var result = service.compute("moto", List.of(FIRST), DESTINATION);

    assertThat(result.distancesM()).containsExactly(1200.0);
    verify(keyPool).recordSuccess(ApiKeyProvider.MAPVINA, "backup-key");
    server.verify();
  }

  private static void assertCode(Runnable call, String code) {
    assertThatThrownBy(call::run)
        .isInstanceOfSatisfying(
            PlaceActionException.class,
            e -> {
              assertThat(e.code()).isEqualTo(code);
              assertThat(e.status()).isEqualTo(HttpStatus.BAD_REQUEST);
            });
  }
}
