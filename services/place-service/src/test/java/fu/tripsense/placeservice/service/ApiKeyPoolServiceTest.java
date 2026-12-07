package fu.tripsense.placeservice.service;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.*;

import fu.tripsense.placeservice.config.ZioMapProperties;
import fu.tripsense.placeservice.domain.model.ApiKeyPoolItem;
import fu.tripsense.placeservice.domain.model.ApiKeyProvider;
import fu.tripsense.placeservice.domain.model.ApiKeyStatus;
import fu.tripsense.placeservice.domain.repository.ApiKeyPoolRepository;
import fu.tripsense.placeservice.providers.mapvina.config.MapVinaProperties;
import fu.tripsense.placeservice.security.ApiKeyCryptoService;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import org.hamcrest.Matchers;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.data.mongodb.core.FindAndModifyOptions;
import org.springframework.data.mongodb.core.MongoTemplate;
import org.springframework.data.mongodb.core.query.Query;
import org.springframework.data.mongodb.core.query.Update;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.test.web.client.MockRestServiceServer;
import org.springframework.web.client.RestClient;
import static org.springframework.test.web.client.match.MockRestRequestMatchers.queryParam;
import static org.springframework.test.web.client.match.MockRestRequestMatchers.requestTo;
import static org.springframework.test.web.client.response.MockRestResponseCreators.withServerError;
import static org.springframework.test.web.client.response.MockRestResponseCreators.withStatus;
import static org.springframework.test.web.client.response.MockRestResponseCreators.withSuccess;

class ApiKeyPoolServiceTest {

  private ApiKeyPoolRepository repository;
  private ZioMapProperties properties;
  private ApiKeyCryptoService cryptoService;
  private MongoTemplate mongoTemplate;
  private ApiKeyPoolService service;

  @BeforeEach
  void setUp() {
    repository = mock(ApiKeyPoolRepository.class);
    properties = new ZioMapProperties();
    cryptoService = new ApiKeyCryptoService("test-secret-at-least-32-bytes-long!!");
    mongoTemplate = mock(MongoTemplate.class);
    service = new ApiKeyPoolService(repository, properties, cryptoService, mongoTemplate);
  }

  @Test
  void addKeys_promotesFirstKeyToActive_whenPoolEmpty() {
    when(repository.findFirstByProviderAndStatusOrderByCreatedAtAsc(
            ApiKeyProvider.ZIOMAP, ApiKeyStatus.ACTIVE))
        .thenReturn(Optional.empty());
    when(repository.save(any(ApiKeyPoolItem.class))).thenAnswer(inv -> inv.getArgument(0));

    List<ApiKeyPoolItem> result = service.addKeys(ApiKeyProvider.ZIOMAP, List.of("key-1", "key-2"));

    assertThat(result).hasSize(2);
    assertThat(result.get(0).getStatus()).isEqualTo(ApiKeyStatus.ACTIVE);
    assertThat(result.get(0).getRawKey()).isEqualTo("key-1");
    assertThat(result.get(0).getEncryptedKey()).isNotNull();
    assertThat(result.get(0).getKeyHash()).isEqualTo(cryptoService.hashKey("key-1"));
    assertThat(result.get(1).getStatus()).isEqualTo(ApiKeyStatus.INACTIVE);
    assertThat(result.get(1).getRawKey()).isEqualTo("key-2");
    assertThat(result.get(1).getEncryptedKey()).isNotNull();
    assertThat(result.get(1).getKeyHash()).isEqualTo(cryptoService.hashKey("key-2"));
    assertThat(properties.getApiKey()).isEqualTo("key-1");
  }

  @Test
  void markExhaustedAndRotate_promotesNextAvailableKey() {
    ApiKeyPoolItem key1 =
        ApiKeyPoolItem.builder()
            .id("id-1")
            .provider(ApiKeyProvider.ZIOMAP)
            .rawKey("key-1")
            .encryptedKey(cryptoService.encrypt("key-1"))
            .keyHash(cryptoService.hashKey("key-1"))
            .status(ApiKeyStatus.ACTIVE)
            .build();

    ApiKeyPoolItem key2 =
        ApiKeyPoolItem.builder()
            .id("id-2")
            .provider(ApiKeyProvider.ZIOMAP)
            .rawKey("key-2")
            .encryptedKey(cryptoService.encrypt("key-2"))
            .keyHash(cryptoService.hashKey("key-2"))
            .status(ApiKeyStatus.INACTIVE)
            .build();

    when(repository.findFirstByProviderAndStatusOrderByCreatedAtAsc(
            ApiKeyProvider.ZIOMAP, ApiKeyStatus.ACTIVE))
        .thenReturn(Optional.of(key1));
    when(repository.save(any(ApiKeyPoolItem.class))).thenAnswer(inv -> inv.getArgument(0));
    when(repository.findFirstByProviderAndStatusInOrderByCreatedAtAsc(
            eq(ApiKeyProvider.ZIOMAP), any()))
        .thenReturn(Optional.of(key2));
    when(repository.findById("id-2")).thenReturn(Optional.of(key2));
    when(mongoTemplate.findAndModify(any(Query.class), any(Update.class), any(FindAndModifyOptions.class), eq(ApiKeyPoolItem.class)))
        .thenReturn(key2);

    Optional<ApiKeyPoolItem> rotated =
        service.markExhaustedAndRotate(ApiKeyProvider.ZIOMAP, "key-1", ApiKeyStatus.EXHAUSTED, "429: Too Many Requests");

    assertThat(rotated).isPresent();
    assertThat(key1.getStatus()).isEqualTo(ApiKeyStatus.EXHAUSTED);
    assertThat(key1.getFailureReason()).contains("429");
  }

  @Test
  void markExhaustedAndRotate_skipsWhenAlreadyRotatedByAnotherThread() {
    ApiKeyPoolItem currentActiveKey =
        ApiKeyPoolItem.builder()
            .id("id-2")
            .provider(ApiKeyProvider.ZIOMAP)
            .rawKey("key-2")
            .encryptedKey(cryptoService.encrypt("key-2"))
            .keyHash(cryptoService.hashKey("key-2"))
            .status(ApiKeyStatus.ACTIVE)
            .build();

    when(repository.findFirstByProviderAndStatusOrderByCreatedAtAsc(
            ApiKeyProvider.ZIOMAP, ApiKeyStatus.ACTIVE))
        .thenReturn(Optional.of(currentActiveKey));

    // A stale request failed on "key-1", but the active key is now "key-2"
    Optional<ApiKeyPoolItem> result =
        service.markExhaustedAndRotate(ApiKeyProvider.ZIOMAP, "key-1", ApiKeyStatus.EXHAUSTED, "429: Too Many Requests");

    assertThat(result).isPresent();
    assertThat(result.get().getId()).isEqualTo("id-2");
    // Verify key2 was NOT modified
    verify(repository, never()).save(any());
  }

  @Test
  void disableKey_setsStatusToDisabled_andPromotesNextStandbyIfActive() {
    ApiKeyPoolItem activeKey =
        ApiKeyPoolItem.builder()
            .id("id-1")
            .provider(ApiKeyProvider.ZIOMAP)
            .rawKey("key-1")
            .encryptedKey(cryptoService.encrypt("key-1"))
            .keyHash(cryptoService.hashKey("key-1"))
            .status(ApiKeyStatus.ACTIVE)
            .build();

    ApiKeyPoolItem standbyKey =
        ApiKeyPoolItem.builder()
            .id("id-2")
            .provider(ApiKeyProvider.ZIOMAP)
            .rawKey("key-2")
            .encryptedKey(cryptoService.encrypt("key-2"))
            .keyHash(cryptoService.hashKey("key-2"))
            .status(ApiKeyStatus.INACTIVE)
            .build();

    when(repository.findById("id-1")).thenReturn(Optional.of(activeKey));
    when(repository.save(any(ApiKeyPoolItem.class))).thenAnswer(inv -> inv.getArgument(0));
    when(repository.findFirstByProviderAndStatusOrderByCreatedAtAsc(
            ApiKeyProvider.ZIOMAP, ApiKeyStatus.ACTIVE))
        .thenReturn(Optional.empty());
    when(repository.findFirstByProviderAndStatusInOrderByCreatedAtAsc(
            eq(ApiKeyProvider.ZIOMAP), any()))
        .thenReturn(Optional.of(standbyKey));
    when(repository.findById("id-2")).thenReturn(Optional.of(standbyKey));
    when(mongoTemplate.findAndModify(any(Query.class), any(Update.class), any(FindAndModifyOptions.class), eq(ApiKeyPoolItem.class)))
        .thenReturn(standbyKey);

    ApiKeyPoolItem disabled = service.disableKey("id-1");

    assertThat(disabled.getStatus()).isEqualTo(ApiKeyStatus.DISABLED);
    verify(repository).save(activeKey);
  }

  @Test
  void resetQuotaAll_restoresOnlyExhaustedKeysToInactive() {
    ApiKeyPoolItem exhaustedKey =
        ApiKeyPoolItem.builder()
            .id("id-1")
            .provider(ApiKeyProvider.ZIOMAP)
            .rawKey("key-1")
            .status(ApiKeyStatus.EXHAUSTED)
            .failureReason("Quota exceeded")
            .build();
    ApiKeyPoolItem creditExceededKey =
        ApiKeyPoolItem.builder()
            .id("id-2")
            .provider(ApiKeyProvider.ZIOMAP)
            .rawKey("key-2")
            .status(ApiKeyStatus.INVALID)
            .failureReason("403 Forbidden: API usage credit exceeded")
            .build();

    List<ApiKeyPoolItem> exhaustedList = new ArrayList<>(List.of(exhaustedKey));
    when(repository.findByProviderAndStatus(ApiKeyProvider.ZIOMAP, ApiKeyStatus.EXHAUSTED))
        .thenReturn(exhaustedList);
    when(repository.findByProviderAndStatus(ApiKeyProvider.ZIOMAP, ApiKeyStatus.INVALID))
        .thenReturn(List.of(creditExceededKey));
    when(repository.countByProviderAndStatus(ApiKeyProvider.ZIOMAP, ApiKeyStatus.ACTIVE))
        .thenReturn(0L);
    when(repository.findFirstByProviderAndStatusOrderByCreatedAtAsc(
            ApiKeyProvider.ZIOMAP, ApiKeyStatus.ACTIVE))
        .thenReturn(Optional.empty());
    when(repository.findFirstByProviderAndStatusInOrderByCreatedAtAsc(
            eq(ApiKeyProvider.ZIOMAP), any()))
        .thenReturn(Optional.of(exhaustedKey));
    when(repository.findById("id-1")).thenReturn(Optional.of(exhaustedKey));
    when(mongoTemplate.findAndModify(any(Query.class), any(Update.class), any(FindAndModifyOptions.class), eq(ApiKeyPoolItem.class)))
        .thenReturn(exhaustedKey);
    when(repository.save(any(ApiKeyPoolItem.class))).thenAnswer(inv -> inv.getArgument(0));

    int count = service.resetQuotaAll(ApiKeyProvider.ZIOMAP);

    assertThat(count).isEqualTo(2);
    assertThat(exhaustedKey.getStatus()).isEqualTo(ApiKeyStatus.INACTIVE);
    assertThat(exhaustedKey.getFailureReason()).isNull();
    assertThat(creditExceededKey.getStatus()).isEqualTo(ApiKeyStatus.INACTIVE);
    assertThat(creditExceededKey.getFailureReason()).isNull();
  }

  @Test
  void setActiveKey_performsAtomicUpdate() {
    ApiKeyPoolItem key3 =
        ApiKeyPoolItem.builder()
            .id("id-3")
            .provider(ApiKeyProvider.ZIOMAP)
            .rawKey("key-3")
            .status(ApiKeyStatus.INACTIVE)
            .build();

    when(repository.findById("id-3")).thenReturn(Optional.of(key3));
    when(mongoTemplate.findAndModify(any(Query.class), any(Update.class), any(FindAndModifyOptions.class), eq(ApiKeyPoolItem.class)))
        .thenReturn(key3);

    ApiKeyPoolItem activated = service.setActiveKey("id-3");

    assertThat(activated.getId()).isEqualTo("id-3");
    verify(mongoTemplate).updateMulti(any(Query.class), any(Update.class), eq(ApiKeyPoolItem.class));
    verify(mongoTemplate).findAndModify(any(Query.class), any(Update.class), any(FindAndModifyOptions.class), eq(ApiKeyPoolItem.class));
  }

  @Test
  void testKeyById_handlesUndecryptableKey() {
    ApiKeyPoolItem badKey =
        ApiKeyPoolItem.builder()
            .id("bad-id")
            .provider(ApiKeyProvider.ZIOMAP)
            .encryptedKey("corrupted-base64-payload")
            .status(ApiKeyStatus.INACTIVE)
            .build();

    when(repository.findById("bad-id")).thenReturn(Optional.of(badKey));
    when(repository.save(any(ApiKeyPoolItem.class))).thenAnswer(inv -> inv.getArgument(0));

    Map<String, Object> result = service.testKeyById("bad-id");

    assertThat(result.get("valid")).isEqualTo(false);
    assertThat(result.get("status")).isEqualTo("INVALID");
    assertThat((String) result.get("failureReason")).contains("Không thể giải mã API Key");
  }

  @Test
  void markExhaustedAndRotate_cyclesBackToOldestExhaustedKey_whenNoStandbyRemaining() {
    ApiKeyPoolItem lastActiveKey =
        ApiKeyPoolItem.builder()
            .id("id-3")
            .provider(ApiKeyProvider.GEMINI)
            .rawKey("key-3")
            .encryptedKey(cryptoService.encrypt("key-3"))
            .keyHash(cryptoService.hashKey("key-3"))
            .status(ApiKeyStatus.ACTIVE)
            .build();

    ApiKeyPoolItem firstExhaustedKey =
        ApiKeyPoolItem.builder()
            .id("id-1")
            .provider(ApiKeyProvider.GEMINI)
            .rawKey("key-1")
            .encryptedKey(cryptoService.encrypt("key-1"))
            .keyHash(cryptoService.hashKey("key-1"))
            .status(ApiKeyStatus.EXHAUSTED)
            .build();

    when(repository.findFirstByProviderAndStatusOrderByCreatedAtAsc(
            ApiKeyProvider.GEMINI, ApiKeyStatus.ACTIVE))
        .thenReturn(Optional.of(lastActiveKey));
    when(repository.save(any(ApiKeyPoolItem.class))).thenAnswer(inv -> inv.getArgument(0));

    // No standby INACTIVE keys left
    when(repository.findFirstByProviderAndStatusInOrderByCreatedAtAsc(
            eq(ApiKeyProvider.GEMINI), any()))
        .thenReturn(Optional.empty());

    // Oldest exhausted key is key-1
    when(repository.findFirstByProviderAndStatusOrderByExhaustedAtAsc(
            ApiKeyProvider.GEMINI, ApiKeyStatus.EXHAUSTED))
        .thenReturn(Optional.of(firstExhaustedKey));
    when(repository.findById("id-1")).thenReturn(Optional.of(firstExhaustedKey));
    when(mongoTemplate.findAndModify(any(Query.class), any(Update.class), any(FindAndModifyOptions.class), eq(ApiKeyPoolItem.class)))
        .thenReturn(firstExhaustedKey);

    Optional<ApiKeyPoolItem> rotated =
        service.markExhaustedAndRotate(
            ApiKeyProvider.GEMINI, "key-3", ApiKeyStatus.EXHAUSTED, "Quota exceeded");

    assertThat(rotated).isPresent();
    assertThat(rotated.get().getId()).isEqualTo("id-1");
  }

  @Test
  void validateKeyWithDetails_mapVina_acceptsOkAndZeroResults() {
    RestClient.Builder builder = RestClient.builder().baseUrl("https://maps.mapvina.com");
    MockRestServiceServer server = MockRestServiceServer.bindTo(builder).build();
    ApiKeyPoolService mapVinaService =
        new ApiKeyPoolService(
            repository, properties, cryptoService, mongoTemplate, new MapVinaProperties(), builder.build());

    server
        .expect(requestTo(Matchers.startsWith("https://maps.mapvina.com/api/v2/place/autocomplete/json")))
        .andExpect(queryParam("new_admin", "true"))
        .andExpect(queryParam("key", "valid-vina-key"))
        .andRespond(withSuccess("{\"status\":\"OK\",\"predictions\":[]}", MediaType.APPLICATION_JSON));

    var okRes = mapVinaService.validateKeyWithDetails(ApiKeyProvider.MAPVINA, "valid-vina-key");
    assertThat(okRes.isValid()).isTrue();
    assertThat(okRes.failureReason()).isNull();

    server.reset();
    server
        .expect(queryParam("key", "valid-vina-key"))
        .andRespond(withSuccess("{\"status\":\"ZERO_RESULTS\",\"predictions\":[]}", MediaType.APPLICATION_JSON));

    var zeroRes = mapVinaService.validateKeyWithDetails(ApiKeyProvider.MAPVINA, "valid-vina-key");
    assertThat(zeroRes.isValid()).isTrue();
    server.verify();
  }

  @Test
  void testKeyById_mapVina_healsExhaustedKeyBackToInactiveWhenValid() {
    RestClient.Builder builder = RestClient.builder().baseUrl("https://maps.mapvina.com");
    MockRestServiceServer server = MockRestServiceServer.bindTo(builder).build();
    ApiKeyPoolService mapVinaService =
        new ApiKeyPoolService(
            repository, properties, cryptoService, mongoTemplate, new MapVinaProperties(), builder.build());

    ApiKeyPoolItem exhaustedKey =
        ApiKeyPoolItem.builder()
            .id("vina-1")
            .provider(ApiKeyProvider.MAPVINA)
            .encryptedKey(cryptoService.encrypt("762f42-real-key-71ab"))
            .maskedKey("762f42...71ab")
            .status(ApiKeyStatus.EXHAUSTED)
            .failureReason("Phản hồi không xác định từ nhà cung cấp")
            .build();

    when(repository.findById("vina-1")).thenReturn(Optional.of(exhaustedKey));
    when(repository.save(any(ApiKeyPoolItem.class))).thenAnswer(inv -> inv.getArgument(0));
    server
        .expect(queryParam("key", "762f42-real-key-71ab"))
        .andRespond(withSuccess("{\"status\":\"OK\",\"predictions\":[]}", MediaType.APPLICATION_JSON));

    Map<String, Object> result = mapVinaService.testKeyById("vina-1");

    assertThat(result.get("valid")).isEqualTo(true);
    assertThat(result.get("status")).isEqualTo("INACTIVE");
    assertThat(exhaustedKey.getFailureReason()).isNull();
    assertThat(exhaustedKey.getExhaustedAt()).isNull();
    server.verify();
  }

  @Test
  void validateKeyWithDetails_mapVina_classifiesQuotaInvalidAndTransient5xx() {
    RestClient.Builder builder = RestClient.builder().baseUrl("https://maps.mapvina.com");
    MockRestServiceServer server = MockRestServiceServer.bindTo(builder).build();
    ApiKeyPoolService mapVinaService =
        new ApiKeyPoolService(
            repository, properties, cryptoService, mongoTemplate, new MapVinaProperties(), builder.build());

    server
        .expect(requestTo(Matchers.anything()))
        .andRespond(withSuccess("{\"status\":\"OVER_QUERY_LIMIT\"}", MediaType.APPLICATION_JSON));
    var overLimit = mapVinaService.validateKeyWithDetails(ApiKeyProvider.MAPVINA, "k1");
    assertThat(overLimit.isValid()).isFalse();
    assertThat(overLimit.suggestedStatus()).isEqualTo(ApiKeyStatus.EXHAUSTED);

    server.reset();
    server
        .expect(requestTo(Matchers.anything()))
        .andRespond(withSuccess("{\"status\":\"REQUEST_DENIED\",\"error_message\":\"Invalid key\"}", MediaType.APPLICATION_JSON));
    var denied = mapVinaService.validateKeyWithDetails(ApiKeyProvider.MAPVINA, "k2");
    assertThat(denied.isValid()).isFalse();
    assertThat(denied.suggestedStatus()).isEqualTo(ApiKeyStatus.INVALID);

    server.reset();
    server
        .expect(requestTo(Matchers.anything()))
        .andRespond(withStatus(HttpStatus.TOO_MANY_REQUESTS));
    var http429 = mapVinaService.validateKeyWithDetails(ApiKeyProvider.MAPVINA, "k3");
    assertThat(http429.isValid()).isFalse();
    assertThat(http429.suggestedStatus()).isEqualTo(ApiKeyStatus.EXHAUSTED);

    server.reset();
    server.expect(requestTo(Matchers.anything())).andRespond(withServerError());
    var http500 = mapVinaService.validateKeyWithDetails(ApiKeyProvider.MAPVINA, "k4");
    assertThat(http500.isValid()).isFalse();
    assertThat(http500.suggestedStatus()).isNull();
  }

  @Test
  void seedInitialKeys_mapVina_seedsOnlyWhenPoolIsCompletelyEmpty() {
    MapVinaProperties mvProps = new MapVinaProperties();
    mvProps.setApiKey("env-vina-key");
    ApiKeyPoolService mapVinaService =
        new ApiKeyPoolService(repository, properties, cryptoService, mongoTemplate, mvProps, null);

    when(repository.countByProvider(ApiKeyProvider.MAPVINA)).thenReturn(0L);
    when(repository.findByProviderAndKeyHash(eq(ApiKeyProvider.MAPVINA), any()))
        .thenReturn(Optional.empty());
    when(repository.save(any(ApiKeyPoolItem.class))).thenAnswer(inv -> inv.getArgument(0));

    mapVinaService.seedInitialKeys();

    verify(repository, times(1)).save(argThat(item -> item.getProvider() == ApiKeyProvider.MAPVINA && item.getStatus() == ApiKeyStatus.ACTIVE));

    reset(repository);
    // When pool already has disabled/exhausted entries, seedInitialKeys must NOT resurrect env key
    when(repository.countByProvider(ApiKeyProvider.MAPVINA)).thenReturn(1L);
    mapVinaService.seedInitialKeys();
    verify(repository, never()).save(argThat(item -> item.getProvider() == ApiKeyProvider.MAPVINA));
  }

  @Test
  void sanitizeErrorMessage_redactsKeyQueryParams() {
    String raw = "GET https://maps.mapvina.com/api/v2/place/autocomplete/json?input=test&key=super-secret-71ab&new_admin=true failed";
    String sanitized = ApiKeyPoolService.sanitizeErrorMessage(raw);
    assertThat(sanitized).doesNotContain("super-secret-71ab");
    assertThat(sanitized).contains("key=***");
  }
}
