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

class RouteDirectionsServiceTest {
  private final ApiKeyPoolService keyPool = mock(ApiKeyPoolService.class);
  private final MapVinaProperties properties = new MapVinaProperties();
  private RouteDirectionsService service;
  private MockRestServiceServer server;

  private static final Point ORIGIN = new Point(16.0678, 108.2208);
  private static final Point DESTINATION = new Point(16.0610, 108.2250);

  @BeforeEach
  void setUp() {
    RestClient.Builder builder = RestClient.builder().baseUrl("https://maps.mapvina.com");
    server = MockRestServiceServer.bindTo(builder).build();
    service = new RouteDirectionsService(builder.build(), keyPool, properties);
    when(keyPool.getActiveKey(ApiKeyProvider.MAPVINA)).thenReturn("server-key");
  }

  private static String route(double distance, double duration, String... pairs) {
    return "{\"distance\":"
        + distance
        + ",\"duration\":"
        + duration
        + ",\"geometry\":{\"coordinates\":["
        + String.join(",", pairs)
        + "]}}";
  }

  private static String ok(String... routes) {
    return "{\"code\":\"Ok\",\"routes\":[" + String.join(",", routes) + "]}";
  }

  @Test
  void asksForTheFullShapeWithAlternativesInOneRequest() {
    server
        .expect(
            requestTo(
                Matchers.startsWith(
                    "https://maps.mapvina.com/route/v1/moto/108.220800,16.067800;108.225000,16.061000")))
        .andExpect(method(HttpMethod.GET))
        .andExpect(queryParam("overview", "full"))
        .andExpect(queryParam("geometries", "geojson"))
        .andExpect(queryParam("alternatives", "true"))
        .andExpect(queryParam("key", "server-key"))
        .andRespond(
            withSuccess(
                ok(route(1335.04, 253.04, "[108.2208,16.0678]", "[108.2250,16.0610]")),
                MediaType.APPLICATION_JSON));

    var result = service.route("moto", ORIGIN, DESTINATION);

    assertThat(result.distanceM()).isEqualTo(1335.0);
    assertThat(result.durationS()).isEqualTo(253.0);
    assertThat(result.path()).containsExactly(List.of(108.2208, 16.0678), List.of(108.225, 16.061));
    assertThat(result.alternativesConsidered()).isEqualTo(1);
    server.verify();
  }

  @Test
  void sendsTheHeadingAndAsksAgainWithoutItWhenNoRoadFits() {
    server
        .expect(requestTo(Matchers.containsString("bearings=90,60")))
        .andRespond(
            withStatus(HttpStatus.BAD_REQUEST)
                .contentType(MediaType.APPLICATION_JSON)
                .body("{\"code\":\"NoSegment\"}"));
    server
        .expect(requestTo(Matchers.not(Matchers.containsString("bearings"))))
        .andRespond(
            withSuccess(
                ok(route(500, 60, "[108.2208,16.0678]", "[108.2250,16.0610]")),
                MediaType.APPLICATION_JSON));

    assertThat(service.route("moto", ORIGIN, DESTINATION, 90).distanceM()).isEqualTo(500.0);
    server.verify();
  }

  @Test
  void keepsTheFastestRoute() {
    server
        .expect(requestTo(Matchers.anything()))
        .andRespond(
            withSuccess(
                ok(
                    route(1500, 400, "[108.1,16.1]", "[108.2,16.2]"),
                    route(2500, 300, "[108.3,16.3]", "[108.4,16.4]")),
                MediaType.APPLICATION_JSON));

    var result = service.route("car", ORIGIN, DESTINATION);

    assertThat(result.durationS()).isEqualTo(300.0);
    assertThat(result.distanceM()).isEqualTo(2500.0);
    assertThat(result.alternativesConsidered()).isEqualTo(2);
  }

  @Test
  void whenTimesAreWithinFivePercentTheShorterRouteWins() {
    server
        .expect(requestTo(Matchers.anything()))
        .andRespond(
            withSuccess(
                ok(
                    route(1700, 300, "[108.1,16.1]", "[108.2,16.2]"),
                    route(1500, 314, "[108.3,16.3]", "[108.4,16.4]")),
                MediaType.APPLICATION_JSON));

    var result = service.route("moto", ORIGIN, DESTINATION);

    assertThat(result.distanceM()).isEqualTo(1500.0);
  }

  @Test
  void aRouteSlowerThanFivePercentLosesEvenIfShorter() {
    server
        .expect(requestTo(Matchers.anything()))
        .andRespond(
            withSuccess(
                ok(
                    route(1700, 300, "[108.1,16.1]", "[108.2,16.2]"),
                    route(1500, 316, "[108.3,16.3]", "[108.4,16.4]")),
                MediaType.APPLICATION_JSON));

    var result = service.route("moto", ORIGIN, DESTINATION);

    assertThat(result.distanceM()).isEqualTo(1700.0);
  }

  @Test
  void longShapesAreReducedToTheCapKeepingBothEnds() {
    List<String> pairs = new ArrayList<>();
    for (int i = 0; i < 2000; i++) {
      double lng = 108.0 + i * 0.0005;
      double lat = 16.0 + Math.sin(i / 30.0) * 0.01;
      pairs.add("[" + lng + "," + lat + "]");
    }
    server
        .expect(requestTo(Matchers.anything()))
        .andRespond(
            withSuccess(
                ok(route(90000, 7000, pairs.toArray(String[]::new))), MediaType.APPLICATION_JSON));

    var result = service.route("car", ORIGIN, DESTINATION);

    assertThat(result.path().size()).isBetween(2, RouteDirectionsService.MAX_PATH_POINTS);
    assertThat(result.path().get(0)).containsExactly(108.0, 16.0);
    assertThat(result.path().get(result.path().size() - 1).get(0)).isEqualTo(108.0 + 1999 * 0.0005);
  }

  @Test
  void straightShapesCollapseToTheirEnds() {
    List<double[]> line = new ArrayList<>();
    for (int i = 0; i < 300; i++) {
      line.add(new double[] {108.0 + i * 0.001, 16.0});
    }
    var reduced = RouteDirectionsService.simplify(line, 80);
    assertThat(reduced).hasSize(2);
  }

  @Test
  void malformedRoutesAreSkippedAndIfNoneIsLeftItIsUnavailable() {
    server
        .expect(requestTo(Matchers.anything()))
        .andRespond(
            withSuccess(
                ok(
                    "{\"distance\":\"x\",\"duration\":5,\"geometry\":{\"coordinates\":[[1,2],[3,4]]}}",
                    route(500, 60, "[108.1,16.1]", "[108.2,16.2]")),
                MediaType.APPLICATION_JSON));
    assertThat(service.route("walk", ORIGIN, DESTINATION).distanceM()).isEqualTo(500.0);

    server.reset();
    server
        .expect(requestTo(Matchers.anything()))
        .andRespond(
            withSuccess(
                ok(
                    "{\"distance\":10,\"duration\":5,\"geometry\":{\"coordinates\":[[1,2]]}}",
                    "{\"distance\":10,\"duration\":5,\"geometry\":{\"coordinates\":[[1,2],[999,4]]}}"),
                MediaType.APPLICATION_JSON));
    assertCode(() -> service.route("walk", ORIGIN, DESTINATION), "MAPVINA_UNAVAILABLE", HttpStatus.SERVICE_UNAVAILABLE);
  }

  @Test
  void noRouteIsReportedAsUnprocessable() {
    server
        .expect(requestTo(Matchers.anything()))
        .andRespond(withSuccess("{\"code\":\"NoRoute\"}", MediaType.APPLICATION_JSON));
    assertCode(() -> service.route("walk", ORIGIN, DESTINATION), "NO_ROUTE", HttpStatus.UNPROCESSABLE_ENTITY);
  }

  @Test
  void providerFailuresAreMappedToSafeErrors() {
    server.expect(requestTo(Matchers.anything())).andRespond(withServerError());
    assertCode(() -> service.route("walk", ORIGIN, DESTINATION), "MAPVINA_UNAVAILABLE", HttpStatus.SERVICE_UNAVAILABLE);

    server.reset();
    server.expect(requestTo(Matchers.anything())).andRespond(withStatus(HttpStatus.TOO_MANY_REQUESTS));
    assertCode(() -> service.route("walk", ORIGIN, DESTINATION), "MAPVINA_RATE_LIMITED", HttpStatus.TOO_MANY_REQUESTS);

    server.reset();
    server
        .expect(requestTo(Matchers.anything()))
        .andRespond(withSuccess("{\"code\":\"InvalidQuery\"}", MediaType.APPLICATION_JSON));
    assertCode(() -> service.route("walk", ORIGIN, DESTINATION), "MAPVINA_UNAVAILABLE", HttpStatus.SERVICE_UNAVAILABLE);
  }

  @Test
  void withoutAnyKeyItIsUnavailable() {
    when(keyPool.getActiveKey(ApiKeyProvider.MAPVINA)).thenReturn(null);
    when(keyPool.listKeys(ApiKeyProvider.MAPVINA)).thenReturn(List.of());
    assertCode(() -> service.route("walk", ORIGIN, DESTINATION), "MAPVINA_UNAVAILABLE", HttpStatus.SERVICE_UNAVAILABLE);
  }

  @Test
  void errorsNeverCarryTheKey() {
    server.expect(requestTo(Matchers.anything())).andRespond(withServerError());
    assertThatThrownBy(() -> service.route("walk", ORIGIN, DESTINATION))
        .satisfies(e -> assertThat(String.valueOf(e.getMessage())).doesNotContain("server-key"));
  }

  @Test
  void rejectsBadInputBeforeCallingMapVina() {
    assertCode(() -> service.route("plane", ORIGIN, DESTINATION), "INVALID_PROFILE", HttpStatus.BAD_REQUEST);
    assertCode(() -> service.route(null, ORIGIN, DESTINATION), "INVALID_PROFILE", HttpStatus.BAD_REQUEST);
    assertCode(() -> service.route("walk", null, DESTINATION), "INVALID_COORDINATES", HttpStatus.BAD_REQUEST);
    assertCode(() -> service.route("walk", ORIGIN, null), "INVALID_COORDINATES", HttpStatus.BAD_REQUEST);
    assertCode(
        () -> service.route("walk", new Point(91.0, 108.0), DESTINATION),
        "INVALID_COORDINATES",
        HttpStatus.BAD_REQUEST);
    assertCode(
        () -> service.route("walk", ORIGIN, new Point(16.0, Double.NaN)),
        "INVALID_COORDINATES",
        HttpStatus.BAD_REQUEST);
    assertCode(
        () -> service.route("walk", new Point(null, 108.0), DESTINATION),
        "INVALID_COORDINATES",
        HttpStatus.BAD_REQUEST);
    server.verify();
  }

  @Test
  void rotatesKeyAndRetriesOnceOn401_andRecordsSuccess() {
    ApiKeyPoolItem standby =
        ApiKeyPoolItem.builder()
            .id("vina-2")
            .provider(ApiKeyProvider.MAPVINA)
            .rawKey("backup-key")
            .maskedKey("backup...key")
            .status(ApiKeyStatus.ACTIVE)
            .build();
    when(keyPool.markExhaustedAndRotate(
            eq(ApiKeyProvider.MAPVINA), eq("server-key"), eq(ApiKeyStatus.INVALID), anyString()))
        .thenReturn(Optional.of(standby));

    server
        .expect(queryParam("key", "server-key"))
        .andRespond(withStatus(HttpStatus.UNAUTHORIZED));
    server
        .expect(queryParam("key", "backup-key"))
        .andRespond(
            withSuccess(
                ok(route(900.0, 120.0, "[108.2208,16.0678]", "[108.2250,16.0610]")),
                MediaType.APPLICATION_JSON));

    var result = service.route("moto", ORIGIN, DESTINATION);

    assertThat(result.distanceM()).isEqualTo(900.0);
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
