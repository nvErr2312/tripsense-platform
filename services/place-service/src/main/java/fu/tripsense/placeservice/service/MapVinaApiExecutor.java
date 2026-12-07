package fu.tripsense.placeservice.service;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import fu.tripsense.placeservice.domain.model.ApiKeyPoolItem;
import fu.tripsense.placeservice.domain.model.ApiKeyProvider;
import fu.tripsense.placeservice.domain.model.ApiKeyStatus;
import fu.tripsense.placeservice.exception.PlaceActionException;
import fu.tripsense.placeservice.providers.mapvina.config.MapVinaProperties;
import java.io.IOException;
import java.net.URI;
import java.nio.charset.StandardCharsets;
import java.util.HashSet;
import java.util.Optional;
import java.util.Set;
import java.util.function.BiFunction;
import lombok.extern.slf4j.Slf4j;
import org.springframework.http.HttpStatus;
import org.springframework.web.client.RestClient;
import org.springframework.web.client.RestClientException;
import org.springframework.web.util.UriBuilder;

/**
 * Shared MapVina HTTP execution wrapper providing fail-closed key resolution, automatic token-pool
 * rotation on quota/auth failures with bounded single retry, and success accounting.
 *
 * <p>Raw API keys are never logged or included in returned error messages.
 */
@Slf4j
final class MapVinaApiExecutor {
  private static final int MAX_ROTATION_RETRIES = 1;
  private static final int MAX_ERROR_BODY_BYTES = 4096;
  private static final ObjectMapper MAPPER = new ObjectMapper();

  private final RestClient client;
  private final ApiKeyPoolService keyPool;
  private final MapVinaProperties properties;

  MapVinaApiExecutor(RestClient client, ApiKeyPoolService keyPool, MapVinaProperties properties) {
    this.client = client;
    this.keyPool = keyPool;
    this.properties = properties;
  }

  /**
   * Executes a MapVina GET request with automatic key rotation (at most 1 retry with a distinct key)
   * when MapVina signals quota exhaustion or key rejection.
   */
  JsonNode getJson(
      BiFunction<UriBuilder, String, URI> uriForKey,
      int maxResponseBytes,
      boolean allowHttp400,
      String rateLimitMessage,
      String unavailableMessage) {
    ResolvedKey resolved = resolveInitialKey(unavailableMessage);
    String currentKey = resolved.rawKey();
    boolean fromPool = resolved.fromPool();

    Set<String> attemptedKeys = new HashSet<>();
    attemptedKeys.add(currentKey);

    for (int attempt = 0; attempt <= MAX_ROTATION_RETRIES; attempt++) {
      final String keyForAttempt = currentKey;
      try {
        JsonNode body =
            executeOnce(
                uriForKey,
                keyForAttempt,
                maxResponseBytes,
                allowHttp400,
                unavailableMessage);
        if (fromPool) {
          keyPool.recordSuccess(ApiKeyProvider.MAPVINA, keyForAttempt);
        }
        return body;
      } catch (KeyRotationSignal signal) {
        if (fromPool) {
          Optional<ApiKeyPoolItem> nextOpt =
              keyPool.markExhaustedAndRotate(
                  ApiKeyProvider.MAPVINA,
                  keyForAttempt,
                  signal.failureStatus(),
                  signal.safeReason());
          if (attempt < MAX_ROTATION_RETRIES && nextOpt.isPresent()) {
            String nextKey = extractRawKey(nextOpt.get());
            if (nextKey != null && !nextKey.isBlank() && !attemptedKeys.contains(nextKey)) {
              log.info(
                  "[MapVinaApiExecutor] Rotated MapVina key after {} and retrying with {}",
                  signal.failureStatus(),
                  nextOpt.get().getMaskedKey());
              currentKey = nextKey;
              attemptedKeys.add(nextKey);
              continue;
            }
          }
        }
        if (signal.rateLimited()) {
          throw new PlaceActionException(
              HttpStatus.TOO_MANY_REQUESTS, "MAPVINA_RATE_LIMITED", rateLimitMessage);
        }
        throw unavailable(unavailableMessage);
      }
    }
    throw unavailable(unavailableMessage);
  }

  private JsonNode executeOnce(
      BiFunction<UriBuilder, String, URI> uriForKey,
      String key,
      int maxResponseBytes,
      boolean allowHttp400,
      String unavailableMessage) {
    try {
      return client
          .get()
          .uri(builder -> uriForKey.apply(builder, key))
          .exchange(
              (request, upstream) -> {
                int statusCode = upstream.getStatusCode().value();
                if (statusCode == 429) {
                  throw new KeyRotationSignal(
                      ApiKeyStatus.EXHAUSTED,
                      true,
                      "429: Hết hạn mức truy vấn MapVina (Rate Limited)");
                }
                if (statusCode == 401 || statusCode == 403) {
                  String errorBody = readBoundedText(upstream, MAX_ERROR_BODY_BYTES);
                  if (keyPool.containsQuotaSignal(errorBody)) {
                    throw new KeyRotationSignal(
                        ApiKeyStatus.EXHAUSTED,
                        true,
                        statusCode + ": Hết hạn mức truy vấn MapVina (Quota Exceeded)");
                  }
                  throw new KeyRotationSignal(
                      ApiKeyStatus.INVALID,
                      false,
                      statusCode + ": API Key MapVina không hợp lệ hoặc bị từ chối");
                }
                if (!upstream.getStatusCode().is2xxSuccessful()
                    && !(allowHttp400 && statusCode == 400)) {
                  throw unavailable(unavailableMessage);
                }

                JsonNode body;
                try {
                  byte[] bytes = upstream.getBody().readNBytes(maxResponseBytes + 1);
                  if (bytes.length > maxResponseBytes) {
                    throw unavailable(unavailableMessage);
                  }
                  body = MAPPER.readTree(bytes);
                } catch (IOException invalid) {
                  throw unavailable(unavailableMessage);
                }

                if (body != null) {
                  checkBodyKeyFailure(body);
                }
                return body;
              });
    } catch (KeyRotationSignal | PlaceActionException expected) {
      throw expected;
    } catch (RestClientException providerFailure) {
      log.warn(
          "[MapVinaApiExecutor] Transient MapVina client failure: {}",
          ApiKeyPoolService.sanitizeErrorMessage(providerFailure.getMessage()));
      throw unavailable(unavailableMessage);
    }
  }

  private void checkBodyKeyFailure(JsonNode body) {
    String status = body.path("status").asText("");
    String code = body.path("code").asText("");
    if ("OVER_QUERY_LIMIT".equals(status) || "TooManyRequests".equalsIgnoreCase(code)) {
      throw new KeyRotationSignal(
          ApiKeyStatus.EXHAUSTED, true, "MapVina OVER_QUERY_LIMIT: Hết hạn mức truy vấn");
    }
    if ("REQUEST_DENIED".equals(status)) {
      String errorMessage = ApiKeyPoolService.sanitizeErrorMessage(body.path("error_message").asText(""));
      if (keyPool.containsQuotaSignal(errorMessage)) {
        throw new KeyRotationSignal(
            ApiKeyStatus.EXHAUSTED, true, "MapVina REQUEST_DENIED: Hết hạn mức truy vấn");
      }
      throw new KeyRotationSignal(
          ApiKeyStatus.INVALID, false, "MapVina REQUEST_DENIED: API Key không hợp lệ hoặc bị từ chối");
    }
  }

  private ResolvedKey resolveInitialKey(String unavailableMessage) {
    String active = keyPool.getActiveKey(ApiKeyProvider.MAPVINA);
    if (active != null && !active.isBlank()) {
      return new ResolvedKey(active, true);
    }
    if (keyPool.listKeys(ApiKeyProvider.MAPVINA).isEmpty()) {
      String envKey = properties != null ? properties.getApiKey() : null;
      if (envKey != null && !envKey.isBlank()) {
        return new ResolvedKey(envKey, false);
      }
    }
    throw unavailable(unavailableMessage);
  }

  private String extractRawKey(ApiKeyPoolItem item) {
    if (item == null) {
      return null;
    }
    if (item.getRawKey() != null && !item.getRawKey().isBlank()) {
      return item.getRawKey();
    }
    return keyPool.resolveRawKey(item);
  }

  private static String readBoundedText(
      org.springframework.http.client.ClientHttpResponse upstream, int limit) {
    try {
      return new String(upstream.getBody().readNBytes(limit), StandardCharsets.UTF_8);
    } catch (IOException e) {
      return "";
    }
  }

  private static PlaceActionException unavailable(String message) {
    return new PlaceActionException(HttpStatus.SERVICE_UNAVAILABLE, "MAPVINA_UNAVAILABLE", message);
  }

  private record ResolvedKey(String rawKey, boolean fromPool) {}

  private static final class KeyRotationSignal extends RuntimeException {
    private final ApiKeyStatus failureStatus;
    private final boolean rateLimited;
    private final String safeReason;

    private KeyRotationSignal(ApiKeyStatus failureStatus, boolean rateLimited, String safeReason) {
      super(safeReason);
      this.failureStatus = failureStatus;
      this.rateLimited = rateLimited;
      this.safeReason = safeReason;
    }

    private ApiKeyStatus failureStatus() {
      return failureStatus;
    }

    private boolean rateLimited() {
      return rateLimited;
    }

    private String safeReason() {
      return safeReason;
    }
  }
}
