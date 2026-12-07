package fu.tripsense.placeservice.service;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import fu.tripsense.placeservice.config.ZioMapProperties;
import fu.tripsense.placeservice.domain.model.ApiKeyPoolItem;
import fu.tripsense.placeservice.domain.model.ApiKeyProvider;
import fu.tripsense.placeservice.domain.model.ApiKeyStatus;
import fu.tripsense.placeservice.domain.repository.ApiKeyPoolRepository;
import fu.tripsense.placeservice.providers.mapvina.config.MapVinaProperties;
import fu.tripsense.placeservice.security.ApiKeyCryptoService;
import jakarta.annotation.PostConstruct;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.concurrent.ConcurrentHashMap;
import java.util.regex.Pattern;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.data.mongodb.core.FindAndModifyOptions;
import org.springframework.data.mongodb.core.MongoTemplate;
import org.springframework.data.mongodb.core.query.Criteria;
import org.springframework.data.mongodb.core.query.Query;
import org.springframework.data.mongodb.core.query.Update;
import org.springframework.stereotype.Service;
import org.springframework.web.client.RestClient;

@Slf4j
@Service
public class ApiKeyPoolService {

  private static final int MAX_VALIDATION_RESPONSE_BYTES = 65536;
  private static final ObjectMapper VALIDATION_MAPPER = new ObjectMapper();
  private static final Pattern QUERY_KEY_PATTERN =
      Pattern.compile("(?i)([?&](?:api_?)?key=)[^&\\s\"'<>]+");

  private final ApiKeyPoolRepository repository;
  private final ZioMapProperties zioMapProperties;
  private final ApiKeyCryptoService apiKeyCryptoService;
  private final MongoTemplate mongoTemplate;
  private final MapVinaProperties mapVinaProperties;
  private final RestClient mapVinaRestClient;

  @Autowired
  public ApiKeyPoolService(
      ApiKeyPoolRepository repository,
      ZioMapProperties zioMapProperties,
      ApiKeyCryptoService apiKeyCryptoService,
      MongoTemplate mongoTemplate,
      MapVinaProperties mapVinaProperties,
      @Qualifier("mapVinaRestClient") RestClient mapVinaRestClient) {
    this.repository = repository;
    this.zioMapProperties = zioMapProperties;
    this.apiKeyCryptoService = apiKeyCryptoService;
    this.mongoTemplate = mongoTemplate;
    this.mapVinaProperties = mapVinaProperties != null ? mapVinaProperties : new MapVinaProperties();
    this.mapVinaRestClient = mapVinaRestClient;
  }

  public ApiKeyPoolService(
      ApiKeyPoolRepository repository,
      ZioMapProperties zioMapProperties,
      ApiKeyCryptoService apiKeyCryptoService,
      MongoTemplate mongoTemplate) {
    this(repository, zioMapProperties, apiKeyCryptoService, mongoTemplate, new MapVinaProperties(), null);
  }

  @Value("${GOOGLE_GENERATIVE_AI_API_KEY:${gemini.api-key:}}")
  private String defaultGeminiKey;

  /** In-memory cache for decrypted active raw keys to avoid repeated AES decryption on every request. */
  private final Map<ApiKeyProvider, CachedActiveKey> activeKeyCache = new ConcurrentHashMap<>();
  private static final Duration CACHE_TTL = Duration.ofMinutes(2);

  private record CachedActiveKey(String keyHash, String rawKey, Instant expiresAt) {}

  @PostConstruct
  public void seedInitialKeys() {
    try {
      // Seed ZioMap key if pool has no active or standby key
      if (repository.countByProviderAndStatus(ApiKeyProvider.ZIOMAP, ApiKeyStatus.ACTIVE) == 0
          && repository.countByProviderAndStatus(ApiKeyProvider.ZIOMAP, ApiKeyStatus.INACTIVE) == 0
          && repository.countByProviderAndStatus(ApiKeyProvider.ZIOMAP, ApiKeyStatus.AVAILABLE) == 0) {
        String initialZioKey = zioMapProperties.getApiKey();
        if (initialZioKey != null && !initialZioKey.isBlank()) {
          saveKeyIfAbsent(ApiKeyProvider.ZIOMAP, initialZioKey, ApiKeyStatus.ACTIVE);
          log.info(
              "[ApiKeyPool] Seeded initial ZioMap API Key from properties: {}",
              ApiKeyPoolItem.mask(initialZioKey));
        }
      }

      // Seed Gemini key if pool has no active or standby key
      if (repository.countByProviderAndStatus(ApiKeyProvider.GEMINI, ApiKeyStatus.ACTIVE) == 0
          && repository.countByProviderAndStatus(ApiKeyProvider.GEMINI, ApiKeyStatus.INACTIVE) == 0
          && repository.countByProviderAndStatus(ApiKeyProvider.GEMINI, ApiKeyStatus.AVAILABLE) == 0) {
        if (defaultGeminiKey != null && !defaultGeminiKey.isBlank()) {
          saveKeyIfAbsent(ApiKeyProvider.GEMINI, defaultGeminiKey, ApiKeyStatus.ACTIVE);
          log.info(
              "[ApiKeyPool] Seeded initial Gemini API Key from environment: {}",
              ApiKeyPoolItem.mask(defaultGeminiKey));
        }
      }

      // Seed MapVina key ONLY when pool has zero entries (strictly preserves fail-closed if admin managed/disabled keys)
      if (repository.countByProvider(ApiKeyProvider.MAPVINA) == 0) {
        String initialMapVinaKey = mapVinaProperties.getApiKey();
        if (initialMapVinaKey != null && !initialMapVinaKey.isBlank()) {
          saveKeyIfAbsent(ApiKeyProvider.MAPVINA, initialMapVinaKey, ApiKeyStatus.ACTIVE);
          log.info(
              "[ApiKeyPool] Seeded initial MapVina API Key from properties: {}",
              ApiKeyPoolItem.mask(initialMapVinaKey));
        }
      }
    } catch (Exception e) {
      log.warn("[ApiKeyPool] Could not seed initial API keys: {}", e.getMessage());
    }
  }

  public String resolveRawKey(ApiKeyPoolItem item) {
    if (item == null) return null;
    if (item.getRawKey() != null && !item.getRawKey().isBlank()) {
      return item.getRawKey();
    }
    if (item.getEncryptedKey() != null && !item.getEncryptedKey().isBlank()) {
      String decrypted = apiKeyCryptoService.decrypt(item.getEncryptedKey());
      item.setRawKey(decrypted);
      return decrypted;
    }
    return null;
  }

  public List<ApiKeyPoolItem> listKeys(ApiKeyProvider provider) {
    return repository.findByProviderOrderByCreatedAtAsc(provider);
  }

  public synchronized List<ApiKeyPoolItem> addKeys(ApiKeyProvider provider, List<String> rawKeys) {
    List<ApiKeyPoolItem> saved = new ArrayList<>();
    boolean hasActive =
        repository
            .findFirstByProviderAndStatusOrderByCreatedAtAsc(provider, ApiKeyStatus.ACTIVE)
            .isPresent();

    for (String raw : rawKeys) {
      if (raw == null || raw.isBlank()) continue;
      String trimmed = raw.trim();
      String keyHash = apiKeyCryptoService.hashKey(trimmed);
      Optional<ApiKeyPoolItem> existing = repository.findByProviderAndKeyHash(provider, keyHash);
      if (existing.isPresent()) {
        ApiKeyPoolItem item = existing.get();
        item.setRawKey(trimmed);
        saved.add(item);
        continue;
      }

      // First key becomes ACTIVE only if no ACTIVE key currently exists
      ApiKeyStatus initialStatus =
          (!hasActive && saved.isEmpty()) ? ApiKeyStatus.ACTIVE : ApiKeyStatus.INACTIVE;

      ApiKeyPoolItem item =
          ApiKeyPoolItem.builder()
              .provider(provider)
              .rawKey(trimmed)
              .encryptedKey(apiKeyCryptoService.encrypt(trimmed))
              .keyHash(keyHash)
              .maskedKey(ApiKeyPoolItem.mask(trimmed))
              .status(initialStatus)
              .createdAt(Instant.now())
              .build();

      ApiKeyPoolItem persisted = repository.save(item);
      saved.add(persisted);

      if (initialStatus == ApiKeyStatus.ACTIVE) {
        hasActive = true;
        cacheActiveKey(provider, keyHash, trimmed);
        if (provider == ApiKeyProvider.ZIOMAP) {
          zioMapProperties.setApiKey(trimmed);
        }
      }
    }
    return saved;
  }

  /**
   * Retrieves the current ACTIVE key item from database.
   * If none is found, attempts to promote the first available standby (INACTIVE / AVAILABLE) key.
   */
  public synchronized Optional<ApiKeyPoolItem> getActiveKeyItem(ApiKeyProvider provider) {
    Optional<ApiKeyPoolItem> active =
        repository.findFirstByProviderAndStatusOrderByCreatedAtAsc(provider, ApiKeyStatus.ACTIVE);
    if (active.isPresent()) {
      resolveRawKey(active.get());
      return active;
    }

    // Auto-promote first standby key if no active key exists
    Optional<ApiKeyPoolItem> standby =
        repository.findFirstByProviderAndStatusInOrderByCreatedAtAsc(
            provider, List.of(ApiKeyStatus.INACTIVE, ApiKeyStatus.AVAILABLE));

    if (standby.isPresent()) {
      return Optional.of(setActiveKey(standby.get().getId()));
    }

    return Optional.empty();
  }

  /**
   * Fast resolution of effective active raw key with in-memory caching.
   */
  public String getActiveKey(ApiKeyProvider provider) {
    CachedActiveKey cached = activeKeyCache.get(provider);
    Instant now = Instant.now();
    if (cached != null && cached.expiresAt().isAfter(now) && cached.rawKey() != null) {
      return cached.rawKey();
    }

    Optional<ApiKeyPoolItem> activeItem = getActiveKeyItem(provider);
    if (activeItem.isPresent()) {
      String raw = resolveRawKey(activeItem.get());
      if (raw != null) {
        cacheActiveKey(provider, activeItem.get().getKeyHash(), raw);
        return raw;
      }
    }

    // Only fallback to static properties if the database pool has ZERO configured keys.
    // If pool has configured keys but none are ACTIVE/AVAILABLE (e.g. all are DISABLED, INVALID, or EXHAUSTED),
    // we must fail closed to respect administrator action and avoid resurrecting exhausted/disabled keys.
    long totalKeysInPool = repository.countByProvider(provider);
    if (totalKeysInPool > 0) {
      log.warn(
          "[ApiKeyPool] All {} configured keys in pool for provider {} are exhausted, invalid, or disabled. Failing closed.",
          totalKeysInPool,
          provider);
      return null;
    }

    // Fallback to static properties if pool is truly empty (unconfigured)
    if (provider == ApiKeyProvider.ZIOMAP) {
      return zioMapProperties.getApiKey();
    } else if (provider == ApiKeyProvider.GEMINI) {
      return defaultGeminiKey;
    } else if (provider == ApiKeyProvider.MAPVINA) {
      return mapVinaProperties.getApiKey();
    }
    return null;
  }

  /**
   * Atomically activates a key and demotes any existing active keys of the same provider to INACTIVE.
   * Immediately invalidates in-memory cache so subsequent requests use the new key without restart.
   */
  public synchronized ApiKeyPoolItem setActiveKey(String id) {
    ApiKeyPoolItem target =
        repository
            .findById(id)
            .orElseThrow(() -> new IllegalArgumentException("API Key not found with id: " + id));

    ApiKeyProvider provider = target.getProvider();

    if (target.getStatus() == ApiKeyStatus.DISABLED) {
      throw new IllegalArgumentException(
          "API Key này đang bị vô hiệu hóa (DISABLED). Vui lòng chuyển sang INACTIVE trước khi kích hoạt.");
    }
    String rawKey = resolveRawKey(target);
    if (rawKey == null || rawKey.isBlank()) {
      throw new IllegalArgumentException(
          "Không thể giải mã API Key này để kích hoạt. Vui lòng kiểm tra lại cấu hình mã hóa.");
    }
    if (target.getStatus() == ApiKeyStatus.INVALID) {
      // Re-validate against provider before refusing activation
      KeyValidationResult validation = validateKeyWithDetails(provider, rawKey);
      if (!validation.isValid()) {
        throw new IllegalArgumentException(
            "API Key này không hợp lệ (" + validation.failureReason() + "), không thể kích hoạt.");
      }
    }

    // 1. Demote any currently ACTIVE keys of this provider to INACTIVE
    Query demoteQuery =
        Query.query(
            Criteria.where("provider")
                .is(provider)
                .and("status")
                .is(ApiKeyStatus.ACTIVE)
                .and("id")
                .ne(id));
    Update demoteUpdate = Update.update("status", ApiKeyStatus.INACTIVE);
    mongoTemplate.updateMulti(demoteQuery, demoteUpdate, ApiKeyPoolItem.class);

    // 2. Atomically promote target key to ACTIVE and clear failure marks
    Query promoteQuery = Query.query(Criteria.where("id").is(id));
    Update promoteUpdate =
        new Update()
            .set("status", ApiKeyStatus.ACTIVE)
            .set("failureReason", null)
            .set("exhaustedAt", null);
    ApiKeyPoolItem updated =
        mongoTemplate.findAndModify(
            promoteQuery,
            promoteUpdate,
            FindAndModifyOptions.options().returnNew(true),
            ApiKeyPoolItem.class);

    if (updated == null) {
      throw new IllegalArgumentException("Không thể kích hoạt API Key với id: " + id);
    }

    updated.setRawKey(rawKey);

    // 3. Update cache & properties
    cacheActiveKey(provider, updated.getKeyHash(), rawKey);
    if (provider == ApiKeyProvider.ZIOMAP && rawKey != null) {
      zioMapProperties.setApiKey(rawKey);
    }

    log.info(
        "[ApiKeyPool] Switched active key atomically for provider {}: {}",
        provider,
        updated.getMaskedKey());
    return updated;
  }

  /**
   * Manually disables a key. Disabled keys will NEVER be auto-promoted or resurrected by quota reset.
   */
  public synchronized ApiKeyPoolItem disableKey(String id) {
    ApiKeyPoolItem target =
        repository
            .findById(id)
            .orElseThrow(() -> new IllegalArgumentException("API Key not found with id: " + id));

    boolean wasActive = target.getStatus() == ApiKeyStatus.ACTIVE;
    ApiKeyProvider provider = target.getProvider();

    target.setStatus(ApiKeyStatus.DISABLED);
    target.setFailureReason("Manually disabled by administrator");
    ApiKeyPoolItem saved = repository.save(target);

    if (wasActive) {
      invalidateCache(provider);
      // Promote next standby key
      getActiveKeyItem(provider);
    }

    log.info("[ApiKeyPool] Key disabled: id={}, provider={}, masked={}", id, provider, target.getMaskedKey());
    return saved;
  }

  /**
   * Re-enables a DISABLED or INVALID key, putting it into INACTIVE standby state.
   */
  public synchronized ApiKeyPoolItem enableKey(String id) {
    ApiKeyPoolItem target =
        repository
            .findById(id)
            .orElseThrow(() -> new IllegalArgumentException("API Key not found with id: " + id));

    target.setStatus(ApiKeyStatus.INACTIVE);
    target.setFailureReason(null);
    target.setExhaustedAt(null);
    ApiKeyPoolItem saved = repository.save(target);

    // If no active key exists, promote this one
    if (repository.countByProviderAndStatus(target.getProvider(), ApiKeyStatus.ACTIVE) == 0) {
      return setActiveKey(id);
    }

    log.info("[ApiKeyPool] Key enabled to INACTIVE: id={}, provider={}, masked={}", id, target.getProvider(), target.getMaskedKey());
    return saved;
  }

  /**
   * Handles quota/rate-limit/auth failure with Anti-Thundering-Herd check.
   * Only rotates if the failed key is STILL the current ACTIVE key.
   */
  public synchronized Optional<ApiKeyPoolItem> markExhaustedAndRotate(
      ApiKeyProvider provider, String failedRawKey, ApiKeyStatus failureStatus, String reason) {
    if (failedRawKey == null || failedRawKey.isBlank()) {
      return getActiveKeyItem(provider);
    }

    String failedKeyHash = apiKeyCryptoService.hashKey(failedRawKey);

    Optional<ApiKeyPoolItem> currentActiveOpt =
        repository.findFirstByProviderAndStatusOrderByCreatedAtAsc(provider, ApiKeyStatus.ACTIVE);

    if (currentActiveOpt.isEmpty()) {
      return promoteNextStandbyKey(provider);
    }

    ApiKeyPoolItem currentActive = currentActiveOpt.get();

    // Anti-Thundering-Herd: If the failed key is NOT the current active key, skip rotating again!
    if (!currentActive.getKeyHash().equals(failedKeyHash)) {
      log.info(
          "[ApiKeyPool] Key {} was already rotated by another thread. Current active key is: {}. Skipping duplicate rotation.",
          ApiKeyPoolItem.mask(failedRawKey),
          currentActive.getMaskedKey());
      return Optional.of(currentActive);
    }

    String safeReason = sanitizeErrorMessage(reason);
    currentActive.setStatus(failureStatus != null ? failureStatus : ApiKeyStatus.EXHAUSTED);
    currentActive.setExhaustedAt(Instant.now());
    currentActive.setFailureReason(safeReason);
    repository.save(currentActive);
    invalidateCache(provider);

    log.warn(
        "[ApiKeyPool] Active key marked {}: provider={}, key={}, reason={}",
        currentActive.getStatus(),
        provider,
        currentActive.getMaskedKey(),
        safeReason);

    return promoteNextStandbyKey(provider);
  }

  public Optional<ApiKeyPoolItem> markExhaustedAndRotate(
      ApiKeyProvider provider, String failedRawKey, String reason) {
    return markExhaustedAndRotate(provider, failedRawKey, ApiKeyStatus.EXHAUSTED, reason);
  }

  private Optional<ApiKeyPoolItem> promoteNextStandbyKey(ApiKeyProvider provider) {
    // 1. Try to find the next INACTIVE / AVAILABLE standby key (1 -> 2 -> 3 ...)
    Optional<ApiKeyPoolItem> nextStandby =
        repository.findFirstByProviderAndStatusInOrderByCreatedAtAsc(
            provider, List.of(ApiKeyStatus.INACTIVE, ApiKeyStatus.AVAILABLE));

    if (nextStandby.isPresent()) {
      ApiKeyPoolItem next = nextStandby.get();
      return Optional.of(setActiveKey(next.getId()));
    }

    // 2. Circular Round-Robin Ring: If all standby keys are exhausted, cycle back to the oldest exhausted key (Last -> 1)
    Optional<ApiKeyPoolItem> oldestExhausted =
        repository.findFirstByProviderAndStatusOrderByExhaustedAtAsc(
            provider, ApiKeyStatus.EXHAUSTED);

    if (oldestExhausted.isEmpty()) {
      oldestExhausted =
          repository.findFirstByProviderAndStatusOrderByCreatedAtAsc(
              provider, ApiKeyStatus.EXHAUSTED);
    }

    if (oldestExhausted.isPresent()) {
      ApiKeyPoolItem recycled = oldestExhausted.get();
      log.info(
          "[ApiKeyPool] All standby keys exhausted for provider {}. Circular ring recycling oldest key back to ACTIVE: {}",
          provider,
          recycled.getMaskedKey());
      return Optional.of(setActiveKey(recycled.getId()));
    }

    log.error("[ApiKeyPool] All keys in pool are exhausted/unavailable for provider={}!", provider);
    return Optional.empty();
  }

  public void recordSuccess(ApiKeyProvider provider, String rawKey) {
    if (rawKey == null || rawKey.isBlank()) return;
    String keyHash = apiKeyCryptoService.hashKey(rawKey);
    repository
        .findByProviderAndKeyHash(provider, keyHash)
        .ifPresent(
            item -> {
              item.setSuccessCount(item.getSuccessCount() + 1);
              item.setLastUsedAt(Instant.now());
              repository.save(item);
            });
  }

  public record KeyValidationResult(boolean isValid, String failureReason, ApiKeyStatus suggestedStatus) {}

  public boolean testKey(ApiKeyProvider provider, String rawKey) {
    return validateKeyWithDetails(provider, rawKey).isValid();
  }

  public KeyValidationResult validateKeyWithDetails(ApiKeyProvider provider, String rawKey) {
    if (rawKey == null || rawKey.isBlank()) {
      return new KeyValidationResult(
          false,
          "Không thể giải mã API Key: Khóa mã hóa không khớp hoặc key bị trống (Decryption failed)",
          ApiKeyStatus.INVALID);
    }
    String trimmed = rawKey.trim();

    try {
      if (provider == ApiKeyProvider.ZIOMAP) {
        String baseUrl = zioMapProperties.getBaseUrl();
        if (baseUrl == null || baseUrl.isBlank()) baseUrl = "https://ziomap-api.socibi.com";
        org.springframework.web.client.RestClient client =
            org.springframework.web.client.RestClient.builder().baseUrl(baseUrl).build();
        var res =
            client
                .get()
                .uri(
                    builder ->
                        builder
                            .path("/api/autocomplete")
                            .queryParam("input", "test")
                            .queryParam("language", "vi")
                            .queryParam("components", "country:vn")
                            .queryParam("key", trimmed)
                            .build())
                .header("x-api-key", trimmed)
                .retrieve()
                .toBodilessEntity();
        if (res.getStatusCode().is2xxSuccessful()) {
          return new KeyValidationResult(true, null, null);
        }
      } else if (provider == ApiKeyProvider.GEMINI) {
        org.springframework.web.client.RestClient client =
            org.springframework.web.client.RestClient.builder()
                .baseUrl("https://generativelanguage.googleapis.com")
                .build();
        var res =
            client.get().uri("/v1beta/models?key=" + trimmed).retrieve().toBodilessEntity();
        if (res.getStatusCode().is2xxSuccessful()) {
          return new KeyValidationResult(true, null, null);
        }
      } else if (provider == ApiKeyProvider.OPENAI) {
        org.springframework.web.client.RestClient client =
            org.springframework.web.client.RestClient.builder()
                .baseUrl("https://api.openai.com")
                .build();
        var res =
            client
                .get()
                .uri("/v1/models")
                .header("Authorization", "Bearer " + trimmed)
                .retrieve()
                .toBodilessEntity();
        if (res.getStatusCode().is2xxSuccessful()) {
          return new KeyValidationResult(true, null, null);
        }
      } else if (provider == ApiKeyProvider.GOOGLE_MAPS) {
        org.springframework.web.client.RestClient client =
            org.springframework.web.client.RestClient.builder()
                .baseUrl("https://maps.googleapis.com")
                .build();
        var res =
            client
                .get()
                .uri("/maps/api/place/autocomplete/json?input=test&key=" + trimmed)
                .retrieve()
                .toBodilessEntity();
        if (res.getStatusCode().is2xxSuccessful()) {
          return new KeyValidationResult(true, null, null);
        }
      } else if (provider == ApiKeyProvider.MAPVINA) {
        return validateMapVinaKey(trimmed);
      }
    } catch (org.springframework.web.client.HttpClientErrorException.TooManyRequests e) {
      log.warn("[ApiKeyPool] Validation 429 Too Many Requests for provider {}: {}", provider, sanitizeErrorMessage(e.getMessage()));
      return new KeyValidationResult(
          false, "429: Hết hạn mức truy vấn nhà cung cấp (Quota Exceeded)", ApiKeyStatus.EXHAUSTED);
    } catch (org.springframework.web.client.HttpClientErrorException.Unauthorized
        | org.springframework.web.client.HttpClientErrorException.Forbidden e) {
      String providerResponse = e.getResponseBodyAsString();
      if (containsQuotaSignal(providerResponse) || containsQuotaSignal(e.getMessage())) {
        log.warn(
            "[ApiKeyPool] Validation quota exhausted for provider {}: {}",
            provider,
            sanitizeErrorMessage(e.getMessage()));
        return new KeyValidationResult(
            false,
            "Hết hạn mức truy vấn nhà cung cấp (Quota Exceeded)",
            ApiKeyStatus.EXHAUSTED);
      }
      log.warn("[ApiKeyPool] Validation 401/403 for provider {}: {}", provider, sanitizeErrorMessage(e.getMessage()));
      return new KeyValidationResult(
          false, "401/403: API Key không hợp lệ hoặc IP bị chặn bởi nhà cung cấp", ApiKeyStatus.INVALID);
    } catch (org.springframework.web.client.HttpServerErrorException e) {
      log.warn("[ApiKeyPool] Validation 5xx error for provider {}: HTTP {}", provider, e.getStatusCode().value());
      return new KeyValidationResult(
          false,
          "Lỗi tạm thời từ máy chủ nhà cung cấp (HTTP " + e.getStatusCode().value() + ")",
          null);
    } catch (org.springframework.web.client.ResourceAccessException e) {
      String safeMsg = sanitizeErrorMessage(e.getMessage());
      log.warn("[ApiKeyPool] Validation network error for provider {}: {}", provider, safeMsg);
      return new KeyValidationResult(
          false, "Lỗi kết nối mạng: Không thể kết nối tới máy chủ nhà cung cấp (" + safeMsg + ")", null);
    } catch (Exception e) {
      String safeMsg = sanitizeErrorMessage(e.getMessage());
      log.warn("[ApiKeyPool] Validation exception for provider {}: {}", provider, safeMsg);
      return new KeyValidationResult(false, "Lỗi kiểm tra kết nối: " + safeMsg, ApiKeyStatus.EXHAUSTED);
    }
    return new KeyValidationResult(false, "Phản hồi không xác định từ nhà cung cấp", ApiKeyStatus.EXHAUSTED);
  }

  private KeyValidationResult validateMapVinaKey(String trimmedKey) {
    RestClient client = resolveMapVinaValidationClient();
    return client
        .get()
        .uri(
            builder ->
                builder
                    .path("/api/v2/place/autocomplete/json")
                    .queryParam("input", "Da Nang")
                    .queryParam("new_admin", true)
                    .queryParam("key", trimmedKey)
                    .build())
        .exchange(
            (request, upstream) -> {
              int statusCode = upstream.getStatusCode().value();
              if (statusCode == 429) {
                return new KeyValidationResult(
                    false,
                    "429: Hết hạn mức truy vấn nhà cung cấp (Quota Exceeded)",
                    ApiKeyStatus.EXHAUSTED);
              }
              if (statusCode == 401 || statusCode == 403) {
                String bodyText = readBoundedBody(upstream);
                if (containsQuotaSignal(bodyText)) {
                  return new KeyValidationResult(
                      false,
                      "Hết hạn mức truy vấn nhà cung cấp (Quota Exceeded)",
                      ApiKeyStatus.EXHAUSTED);
                }
                return new KeyValidationResult(
                    false,
                    "401/403: API Key không hợp lệ hoặc bị từ chối bởi MapVina",
                    ApiKeyStatus.INVALID);
              }
              if (upstream.getStatusCode().is5xxServerError()) {
                return new KeyValidationResult(
                    false,
                    "Lỗi tạm thời từ máy chủ MapVina (HTTP " + statusCode + ")",
                    null);
              }
              if (!upstream.getStatusCode().is2xxSuccessful()) {
                return new KeyValidationResult(
                    false,
                    "MapVina trả về lỗi HTTP " + statusCode,
                    null);
              }
              String bodyText = readBoundedBody(upstream);
              try {
                JsonNode root = VALIDATION_MAPPER.readTree(bodyText);
                String status = root.path("status").asText("");
                if ("OK".equals(status) || "ZERO_RESULTS".equals(status)) {
                  return new KeyValidationResult(true, null, null);
                }
                if ("OVER_QUERY_LIMIT".equals(status)) {
                  return new KeyValidationResult(
                      false,
                      "Hết hạn mức truy vấn MapVina (OVER_QUERY_LIMIT)",
                      ApiKeyStatus.EXHAUSTED);
                }
                if ("REQUEST_DENIED".equals(status)) {
                  String errorMsg = sanitizeErrorMessage(root.path("error_message").asText(""));
                  if (containsQuotaSignal(errorMsg)) {
                    return new KeyValidationResult(
                        false,
                        "Hết hạn mức truy vấn nhà cung cấp (Quota Exceeded)",
                        ApiKeyStatus.EXHAUSTED);
                  }
                  return new KeyValidationResult(
                      false,
                      "401/403: API Key không hợp lệ hoặc bị từ chối bởi MapVina",
                      ApiKeyStatus.INVALID);
                }
                return new KeyValidationResult(
                    false,
                    "Phản hồi không hợp lệ từ MapVina" + (status.isBlank() ? "" : " (" + status + ")"),
                    null);
              } catch (IOException parseErr) {
                return new KeyValidationResult(
                    false, "Phản hồi JSON không hợp lệ từ MapVina", null);
              }
            });
  }

  private RestClient resolveMapVinaValidationClient() {
    if (mapVinaRestClient != null) {
      return mapVinaRestClient;
    }
    String baseUrl = mapVinaProperties.getBaseUrl();
    if (baseUrl == null || baseUrl.isBlank()) {
      baseUrl = "https://maps.mapvina.com";
    }
    java.net.URI baseUri = java.net.URI.create(baseUrl);
    if (!"https".equalsIgnoreCase(baseUri.getScheme())
        || !"maps.mapvina.com".equalsIgnoreCase(baseUri.getHost())
        || baseUri.getUserInfo() != null
        || baseUri.getPort() != -1) {
      throw new IllegalArgumentException("MapVina base URL must use https://maps.mapvina.com");
    }
    return RestClient.builder().baseUrl(baseUri.toString()).build();
  }

  private static String readBoundedBody(org.springframework.http.client.ClientHttpResponse upstream) {
    try {
      byte[] bytes = upstream.getBody().readNBytes(MAX_VALIDATION_RESPONSE_BYTES);
      return new String(bytes, StandardCharsets.UTF_8);
    } catch (IOException e) {
      return "";
    }
  }

  static String sanitizeErrorMessage(String value) {
    if (value == null || value.isBlank()) {
      return value;
    }
    return QUERY_KEY_PATTERN.matcher(value).replaceAll("$1***");
  }

  boolean containsQuotaSignal(String value) {
    if (value == null) return false;
    String lower = value.toLowerCase(java.util.Locale.ROOT);
    return lower.contains("quota")
        || lower.contains("credit")
        || lower.contains("rate limit")
        || lower.contains("too many requests")
        || lower.contains("usage limit");
  }

  public Map<String, Object> testKeyById(String id) {
    ApiKeyPoolItem target =
        repository
            .findById(id)
            .orElseThrow(() -> new IllegalArgumentException("API Key not found with id: " + id));

    ApiKeyProvider provider = target.getProvider();
    String rawKey = resolveRawKey(target);
    KeyValidationResult result = validateKeyWithDetails(provider, rawKey);

    if (result.isValid()) {
      if (target.getStatus() == ApiKeyStatus.EXHAUSTED || target.getStatus() == ApiKeyStatus.INVALID) {
        target.setStatus(ApiKeyStatus.INACTIVE);
        target.setFailureReason(null);
        target.setExhaustedAt(null);
        repository.save(target);
      }
    } else {
      boolean wasActive = target.getStatus() == ApiKeyStatus.ACTIVE;
      ApiKeyStatus newStatus =
          result.suggestedStatus() != null ? result.suggestedStatus() : target.getStatus();
      target.setStatus(newStatus);
      target.setFailureReason(result.failureReason());
      if (newStatus == ApiKeyStatus.EXHAUSTED) {
        target.setExhaustedAt(Instant.now());
      }
      repository.save(target);
      if (wasActive && newStatus != ApiKeyStatus.ACTIVE) {
        invalidateCache(provider);
        getActiveKeyItem(provider);
      }
    }

    return Map.of(
        "id", id,
        "valid", result.isValid(),
        "status", target.getStatus().name(),
        "maskedKey", target.getMaskedKey() != null ? target.getMaskedKey() : "",
        "failureReason", target.getFailureReason() != null ? target.getFailureReason() : "");
  }

  public synchronized void deleteKey(String id) {
    repository
        .findById(id)
        .ifPresent(
            item -> {
              boolean wasActive = item.getStatus() == ApiKeyStatus.ACTIVE;
              ApiKeyProvider provider = item.getProvider();
              repository.deleteById(id);
              if (wasActive) {
                invalidateCache(provider);
                getActiveKeyItem(provider);
              }
            });
  }

  /**
   * Resets EXHAUSTED keys (and any keys misclassified as INVALID with quota errors) back to INACTIVE standby.
   */
  public synchronized int resetQuotaAll(ApiKeyProvider provider) {
    List<ApiKeyPoolItem> exhausted =
        repository.findByProviderAndStatus(provider, ApiKeyStatus.EXHAUSTED);
    int count = 0;
    for (ApiKeyPoolItem item : exhausted) {
      item.setStatus(ApiKeyStatus.INACTIVE);
      item.setFailureReason(null);
      item.setExhaustedAt(null);
      repository.save(item);
      count++;
    }

    // Also heal any keys previously misclassified as INVALID with quota/rate-limit reasons
    List<ApiKeyPoolItem> invalidList =
        repository.findByProviderAndStatus(provider, ApiKeyStatus.INVALID);
    for (ApiKeyPoolItem item : invalidList) {
      String reason = item.getFailureReason();
      if (containsQuotaSignal(reason)) {
        item.setStatus(ApiKeyStatus.INACTIVE);
        item.setFailureReason(null);
        item.setExhaustedAt(null);
        repository.save(item);
        count++;
      }
    }

    if (repository.countByProviderAndStatus(provider, ApiKeyStatus.ACTIVE) == 0) {
      getActiveKeyItem(provider);
    }
    invalidateCache(provider);
    log.info("[ApiKeyPool] Reset quota for {} keys of provider {}", count, provider);
    return count;
  }

  public void invalidateCache(ApiKeyProvider provider) {
    activeKeyCache.remove(provider);
  }

  private void cacheActiveKey(ApiKeyProvider provider, String keyHash, String rawKey) {
    if (rawKey != null && !rawKey.isBlank()) {
      activeKeyCache.put(
          provider, new CachedActiveKey(keyHash, rawKey, Instant.now().plus(CACHE_TTL)));
    }
  }

  private void saveKeyIfAbsent(ApiKeyProvider provider, String rawKey, ApiKeyStatus status) {
    if (rawKey == null || rawKey.isBlank()) return;
    String trimmed = rawKey.trim();
    String keyHash = apiKeyCryptoService.hashKey(trimmed);
    if (repository.findByProviderAndKeyHash(provider, keyHash).isEmpty()) {
      repository.save(
          ApiKeyPoolItem.builder()
              .provider(provider)
              .rawKey(trimmed)
              .encryptedKey(apiKeyCryptoService.encrypt(trimmed))
              .keyHash(keyHash)
              .maskedKey(ApiKeyPoolItem.mask(trimmed))
              .status(status)
              .createdAt(Instant.now())
              .build());
    }
  }
}
