package fu.tripsense.tripservice.client;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import java.util.Collection;
import java.util.Collections;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.function.Function;
import java.util.stream.Collectors;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.core.ParameterizedTypeReference;
import org.springframework.http.MediaType;
import org.springframework.stereotype.Component;
import org.springframework.web.client.RestClient;

/** Resolves public user display names and avatars from user-service without exposing emails. */
@Component
@RequiredArgsConstructor
@Slf4j
public class UserPublicProfileClient {

  private final RestClient.Builder restClientBuilder;

  @Value("${user-service.url:http://localhost:8081}")
  private String userServiceUrl;

  @JsonIgnoreProperties(ignoreUnknown = true)
  public record PublicProfileSummary(UUID userId, String displayName, String avatarUrl) {}

  @JsonIgnoreProperties(ignoreUnknown = true)
  public record ApiResponseEnvelope<T>(boolean success, String message, T data) {}

  public record BatchRequest(Collection<UUID> userIds) {}

  public Map<UUID, PublicProfileSummary> fetchPublicProfiles(Collection<UUID> userIds) {
    if (userIds == null || userIds.isEmpty()) {
      return Collections.emptyMap();
    }
    try {
      ApiResponseEnvelope<List<PublicProfileSummary>> response =
          restClientBuilder
              .build()
              .post()
              .uri(userServiceUrl + "/api/users/public-profiles:batch")
              .contentType(MediaType.APPLICATION_JSON)
              .body(new BatchRequest(userIds))
              .retrieve()
              .body(
                  new ParameterizedTypeReference<
                      ApiResponseEnvelope<List<PublicProfileSummary>>>() {});

      if (response == null || response.data() == null) {
        return Collections.emptyMap();
      }
      return response.data().stream()
          .filter(profile -> profile.userId() != null)
          .collect(
              Collectors.toMap(
                  PublicProfileSummary::userId, Function.identity(), (first, second) -> first));
    } catch (Exception ex) {
      log.warn("Failed to retrieve public profiles from user-service: {}", ex.getMessage());
      return Collections.emptyMap();
    }
  }
}
