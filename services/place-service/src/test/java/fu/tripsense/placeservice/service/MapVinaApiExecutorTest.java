package fu.tripsense.placeservice.service;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.client.match.MockRestRequestMatchers.queryParam;
import static org.springframework.test.web.client.match.MockRestRequestMatchers.requestTo;
import static org.springframework.test.web.client.response.MockRestResponseCreators.withServerError;
import static org.springframework.test.web.client.response.MockRestResponseCreators.withStatus;
import static org.springframework.test.web.client.response.MockRestResponseCreators.withSuccess;

import com.fasterxml.jackson.databind.JsonNode;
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
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.test.web.client.MockRestServiceServer;
import org.springframework.web.client.RestClient;

class MapVinaApiExecutorTest {

  private ApiKeyPoolService keyPool;
  private MapVinaProperties properties;
  private MockRestServiceServer server;
  private MapVinaApiExecutor executor;

  @BeforeEach
  void setUp() {
    keyPool = mock(ApiKeyPoolService.class);
    properties = new MapVinaProperties();
    RestClient.Builder builder = RestClient.builder().baseUrl("https://maps.mapvina.com");
    server = MockRestServiceServer.bindTo(builder).build();
    executor = new MapVinaApiExecutor(builder.build(), keyPool, properties);
  }

  private JsonNode callSample(boolean allowHttp400) {
    return executor.getJson(
        (b, key) -> b.path("/api/v2/place/autocomplete/json").queryParam("key", key).build(),
        65536,
        allowHttp400,
        "Rate limited",
        "Unavailable");
  }

  @Test
  void rotatesAndRetriesOnceOnHttp429_andRecordsSuccessOnSecondKey() {
    when(keyPool.getActiveKey(ApiKeyProvider.MAPVINA)).thenReturn("key-1");
    ApiKeyPoolItem key2 =
        ApiKeyPoolItem.builder()
            .id("id-2")
            .provider(ApiKeyProvider.MAPVINA)
            .rawKey("key-2")
            .maskedKey("key-2...mask")
            .status(ApiKeyStatus.ACTIVE)
            .build();
    when(keyPool.markExhaustedAndRotate(
            eq(ApiKeyProvider.MAPVINA), eq("key-1"), eq(ApiKeyStatus.EXHAUSTED), anyString()))
        .thenReturn(Optional.of(key2));

    server
        .expect(queryParam("key", "key-1"))
        .andRespond(withStatus(HttpStatus.TOO_MANY_REQUESTS));
    server
        .expect(queryParam("key", "key-2"))
        .andRespond(withSuccess("{\"status\":\"OK\",\"predictions\":[]}", MediaType.APPLICATION_JSON));

    JsonNode body = callSample(false);

    assertThat(body.path("status").asText()).isEqualTo("OK");
    verify(keyPool)
        .markExhaustedAndRotate(
            eq(ApiKeyProvider.MAPVINA), eq("key-1"), eq(ApiKeyStatus.EXHAUSTED), anyString());
    verify(keyPool).recordSuccess(ApiKeyProvider.MAPVINA, "key-2");
    verify(keyPool, never()).recordSuccess(ApiKeyProvider.MAPVINA, "key-1");
    server.verify();
  }

  @Test
  void rotatesAndRetriesOnceOnOverQueryLimitBody() {
    when(keyPool.getActiveKey(ApiKeyProvider.MAPVINA)).thenReturn("key-1");
    ApiKeyPoolItem key2 =
        ApiKeyPoolItem.builder()
            .id("id-2")
            .provider(ApiKeyProvider.MAPVINA)
            .rawKey("key-2")
            .maskedKey("key-2...mask")
            .status(ApiKeyStatus.ACTIVE)
            .build();
    when(keyPool.markExhaustedAndRotate(
            eq(ApiKeyProvider.MAPVINA), eq("key-1"), eq(ApiKeyStatus.EXHAUSTED), anyString()))
        .thenReturn(Optional.of(key2));

    server
        .expect(queryParam("key", "key-1"))
        .andRespond(withSuccess("{\"status\":\"OVER_QUERY_LIMIT\"}", MediaType.APPLICATION_JSON));
    server
        .expect(queryParam("key", "key-2"))
        .andRespond(withSuccess("{\"status\":\"ZERO_RESULTS\",\"predictions\":[]}", MediaType.APPLICATION_JSON));

    JsonNode body = callSample(false);

    assertThat(body.path("status").asText()).isEqualTo("ZERO_RESULTS");
    verify(keyPool).recordSuccess(ApiKeyProvider.MAPVINA, "key-2");
    server.verify();
  }

  @Test
  void rotatesAsInvalidOn401AndRequestDenied_andRetriesWithStandby() {
    when(keyPool.getActiveKey(ApiKeyProvider.MAPVINA)).thenReturn("bad-key");
    ApiKeyPoolItem goodKey =
        ApiKeyPoolItem.builder()
            .id("id-2")
            .provider(ApiKeyProvider.MAPVINA)
            .rawKey("good-key")
            .maskedKey("good-...key")
            .status(ApiKeyStatus.ACTIVE)
            .build();
    when(keyPool.markExhaustedAndRotate(
            eq(ApiKeyProvider.MAPVINA), eq("bad-key"), eq(ApiKeyStatus.INVALID), anyString()))
        .thenReturn(Optional.of(goodKey));

    server
        .expect(queryParam("key", "bad-key"))
        .andRespond(withStatus(HttpStatus.UNAUTHORIZED).body("{\"error\":\"invalid api key\"}"));
    server
        .expect(queryParam("key", "good-key"))
        .andRespond(withSuccess("{\"status\":\"OK\"}", MediaType.APPLICATION_JSON));

    JsonNode body = callSample(false);

    assertThat(body.path("status").asText()).isEqualTo("OK");
    verify(keyPool)
        .markExhaustedAndRotate(
            eq(ApiKeyProvider.MAPVINA), eq("bad-key"), eq(ApiKeyStatus.INVALID), anyString());
    verify(keyPool).recordSuccess(ApiKeyProvider.MAPVINA, "good-key");
    server.verify();
  }

  @Test
  void rotatesAsExhaustedOn403WithQuotaSignal() {
    when(keyPool.getActiveKey(ApiKeyProvider.MAPVINA)).thenReturn("key-1");
    when(keyPool.containsQuotaSignal(anyString())).thenAnswer(inv -> {
      String s = inv.getArgument(0);
      return s != null && s.toLowerCase().contains("quota");
    });
    when(keyPool.markExhaustedAndRotate(
            eq(ApiKeyProvider.MAPVINA), eq("key-1"), eq(ApiKeyStatus.EXHAUSTED), anyString()))
        .thenReturn(Optional.empty());

    server
        .expect(queryParam("key", "key-1"))
        .andRespond(withStatus(HttpStatus.FORBIDDEN).body("{\"message\":\"API quota exceeded\"}"));

    assertThatThrownBy(() -> callSample(false))
        .isInstanceOfSatisfying(
            PlaceActionException.class,
            e -> {
              assertThat(e.code()).isEqualTo("MAPVINA_RATE_LIMITED");
              assertThat(e.status()).isEqualTo(HttpStatus.TOO_MANY_REQUESTS);
            });
    verify(keyPool)
        .markExhaustedAndRotate(
            eq(ApiKeyProvider.MAPVINA), eq("key-1"), eq(ApiKeyStatus.EXHAUSTED), anyString());
    server.verify();
  }

  @Test
  void doesNotRetrySameKeyWhenCircularRecycleReturnsAlreadyAttemptedKey() {
    when(keyPool.getActiveKey(ApiKeyProvider.MAPVINA)).thenReturn("only-key");
    ApiKeyPoolItem recycledSame =
        ApiKeyPoolItem.builder()
            .id("id-1")
            .provider(ApiKeyProvider.MAPVINA)
            .rawKey("only-key")
            .maskedKey("only-...key")
            .status(ApiKeyStatus.ACTIVE)
            .build();
    when(keyPool.markExhaustedAndRotate(
            eq(ApiKeyProvider.MAPVINA), eq("only-key"), eq(ApiKeyStatus.EXHAUSTED), anyString()))
        .thenReturn(Optional.of(recycledSame));

    // Expect EXACTLY ONE upstream call (no duplicate hit on recycled same key)
    server
        .expect(queryParam("key", "only-key"))
        .andRespond(withStatus(HttpStatus.TOO_MANY_REQUESTS));

    assertThatThrownBy(() -> callSample(false))
        .isInstanceOfSatisfying(
            PlaceActionException.class,
            e -> assertThat(e.code()).isEqualTo("MAPVINA_RATE_LIMITED"));

    verify(keyPool, times(1))
        .markExhaustedAndRotate(
            eq(ApiKeyProvider.MAPVINA), eq("only-key"), eq(ApiKeyStatus.EXHAUSTED), anyString());
    server.verify();
  }

  @Test
  void marksSecondKeyExhaustedWhenRetryAlsoFails_withoutThirdAttempt() {
    when(keyPool.getActiveKey(ApiKeyProvider.MAPVINA)).thenReturn("key-1");
    ApiKeyPoolItem key2 =
        ApiKeyPoolItem.builder()
            .id("id-2")
            .provider(ApiKeyProvider.MAPVINA)
            .rawKey("key-2")
            .maskedKey("key-2...mask")
            .status(ApiKeyStatus.ACTIVE)
            .build();
    ApiKeyPoolItem key3 =
        ApiKeyPoolItem.builder()
            .id("id-3")
            .provider(ApiKeyProvider.MAPVINA)
            .rawKey("key-3")
            .maskedKey("key-3...mask")
            .status(ApiKeyStatus.ACTIVE)
            .build();
    when(keyPool.markExhaustedAndRotate(
            eq(ApiKeyProvider.MAPVINA), eq("key-1"), eq(ApiKeyStatus.EXHAUSTED), anyString()))
        .thenReturn(Optional.of(key2));
    when(keyPool.markExhaustedAndRotate(
            eq(ApiKeyProvider.MAPVINA), eq("key-2"), eq(ApiKeyStatus.EXHAUSTED), anyString()))
        .thenReturn(Optional.of(key3));

    server.expect(queryParam("key", "key-1")).andRespond(withStatus(HttpStatus.TOO_MANY_REQUESTS));
    server.expect(queryParam("key", "key-2")).andRespond(withStatus(HttpStatus.TOO_MANY_REQUESTS));

    assertThatThrownBy(() -> callSample(false))
        .isInstanceOfSatisfying(
            PlaceActionException.class,
            e -> assertThat(e.code()).isEqualTo("MAPVINA_RATE_LIMITED"));

    // Both failed keys were rotated, and key-3 was NOT called in this request (capped at 2 attempts)
    verify(keyPool)
        .markExhaustedAndRotate(
            eq(ApiKeyProvider.MAPVINA), eq("key-1"), eq(ApiKeyStatus.EXHAUSTED), anyString());
    verify(keyPool)
        .markExhaustedAndRotate(
            eq(ApiKeyProvider.MAPVINA), eq("key-2"), eq(ApiKeyStatus.EXHAUSTED), anyString());
    verify(keyPool, never()).recordSuccess(any(), any());
    server.verify();
  }

  @Test
  void doesNotRotateOnHttp500OrAllowedHttp400OsrmNoRoute() {
    when(keyPool.getActiveKey(ApiKeyProvider.MAPVINA)).thenReturn("key-1");

    server.expect(requestTo(Matchers.anything())).andRespond(withServerError());
    assertThatThrownBy(() -> callSample(false))
        .isInstanceOfSatisfying(
            PlaceActionException.class, e -> assertThat(e.code()).isEqualTo("MAPVINA_UNAVAILABLE"));
    verify(keyPool, never()).markExhaustedAndRotate(any(), any(), any(), any());

    server.reset();
    server
        .expect(requestTo(Matchers.anything()))
        .andRespond(
            withStatus(HttpStatus.BAD_REQUEST)
                .contentType(MediaType.APPLICATION_JSON)
                .body("{\"code\":\"NoRoute\"}"));
    JsonNode body = callSample(true);
    assertThat(body.path("code").asText()).isEqualTo("NoRoute");
    verify(keyPool, never()).markExhaustedAndRotate(any(), any(), any(), any());
    verify(keyPool).recordSuccess(ApiKeyProvider.MAPVINA, "key-1");
  }

  @Test
  void failsClosedWhenPoolHasDisabledOrExhaustedKeys_neverFallsBackToEnv() {
    properties.setApiKey("env-secret-key");
    when(keyPool.getActiveKey(ApiKeyProvider.MAPVINA)).thenReturn(null);
    when(keyPool.listKeys(ApiKeyProvider.MAPVINA))
        .thenReturn(
            List.of(
                ApiKeyPoolItem.builder()
                    .id("id-1")
                    .provider(ApiKeyProvider.MAPVINA)
                    .status(ApiKeyStatus.DISABLED)
                    .build()));

    assertThatThrownBy(() -> callSample(false))
        .isInstanceOfSatisfying(
            PlaceActionException.class, e -> assertThat(e.code()).isEqualTo("MAPVINA_UNAVAILABLE"));
    server.verify();
  }
}
