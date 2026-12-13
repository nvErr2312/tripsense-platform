package fu.tripsense.userservice.service;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import io.jsonwebtoken.Claims;
import io.jsonwebtoken.Jws;
import io.jsonwebtoken.JwsHeader;
import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.SigningKeyResolverAdapter;
import java.math.BigInteger;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.security.Key;
import java.security.KeyFactory;
import java.security.MessageDigest;
import java.security.spec.RSAPublicKeySpec;
import java.time.Duration;
import java.util.Arrays;
import java.util.Base64;
import java.util.HexFormat;
import java.util.List;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.security.authentication.BadCredentialsException;
import org.springframework.stereotype.Component;

/**
 * Verifies a Sign in with Apple identity token: RS256 signature against Apple's published keys,
 * issuer, audience (our bundle ID), expiry and the nonce the app sent to Apple.
 */
@Component
@Slf4j
public class AppleTokenVerifier {

  static final String ISSUER = "https://appleid.apple.com";
  private static final String KEYS_URL = "https://appleid.apple.com/auth/keys";

  /** What we need from a verified token. */
  public record AppleIdentity(String subject, String email, boolean emailVerified) {}

  @Value("${oauth.apple.client-ids:}")
  private String clientIds = "";

  private final ObjectMapper objectMapper = new ObjectMapper();
  private final Map<String, Key> keysByKid = new ConcurrentHashMap<>();
  private volatile long keysFetchedAtMs = 0;

  public AppleIdentity verify(String identityToken, String rawNonce) {
    List<String> audiences = audiences();
    if (audiences.isEmpty()) {
      log.error("Apple login attempted but APPLE_CLIENT_IDS is not configured on the server");
      throw new BadCredentialsException("Apple authentication is not configured on this server");
    }
    if (identityToken == null || identityToken.isBlank()) {
      throw new BadCredentialsException("Apple identity token is required");
    }
    try {
      Jws<Claims> jws =
          Jwts.parserBuilder()
              .requireIssuer(ISSUER)
              .setAllowedClockSkewSeconds(60)
              .setSigningKeyResolver(
                  new SigningKeyResolverAdapter() {
                    @Override
                    public Key resolveSigningKey(JwsHeader header, Claims claims) {
                      return keyFor(header.getKeyId());
                    }
                  })
              .build()
              .parseClaimsJws(identityToken);
      Claims claims = jws.getBody();

      if (!"RS256".equals(jws.getHeader().getAlgorithm())) {
        throw new BadCredentialsException("Invalid Apple identity token");
      }
      if (!audiences.contains(claims.getAudience())) {
        throw new BadCredentialsException("Invalid Apple identity token");
      }
      String expectedNonce = sha256Hex(rawNonce);
      Object nonce = claims.get("nonce");
      if (nonce == null || !MessageDigest.isEqual(
          expectedNonce.getBytes(StandardCharsets.UTF_8),
          nonce.toString().getBytes(StandardCharsets.UTF_8))) {
        throw new BadCredentialsException("Invalid Apple identity token");
      }
      String email = claims.get("email", String.class);
      // Apple sends email_verified as a boolean or as the string "true".
      boolean verified = "true".equalsIgnoreCase(String.valueOf(claims.get("email_verified")));
      return new AppleIdentity(claims.getSubject(), email, verified);
    } catch (BadCredentialsException e) {
      throw e;
    } catch (Exception e) {
      log.warn("Apple identity token rejected: {}", e.getClass().getSimpleName());
      throw new BadCredentialsException("Invalid or expired Apple identity token", e);
    }
  }

  private List<String> audiences() {
    return Arrays.stream(clientIds == null ? new String[0] : clientIds.split(","))
        .map(String::trim)
        .filter(s -> !s.isEmpty())
        .toList();
  }

  private Key keyFor(String kid) {
    if (kid == null) {
      throw new BadCredentialsException("Invalid Apple identity token");
    }
    Key key = keysByKid.get(kid);
    long now = System.currentTimeMillis();
    // Refresh when the key is unknown, but at most once a minute.
    if (key == null && now - keysFetchedAtMs > 60_000) {
      refreshKeys();
      key = keysByKid.get(kid);
    }
    if (key == null) {
      throw new BadCredentialsException("Invalid Apple identity token");
    }
    return key;
  }

  private synchronized void refreshKeys() {
    try {
      JsonNode keys = objectMapper.readTree(fetchKeysJson()).path("keys");
      KeyFactory factory = KeyFactory.getInstance("RSA");
      for (JsonNode k : keys) {
        if (!"RSA".equals(k.path("kty").asText())) {
          continue;
        }
        BigInteger n = new BigInteger(1, Base64.getUrlDecoder().decode(k.path("n").asText()));
        BigInteger e = new BigInteger(1, Base64.getUrlDecoder().decode(k.path("e").asText()));
        keysByKid.put(k.path("kid").asText(), factory.generatePublic(new RSAPublicKeySpec(n, e)));
      }
      keysFetchedAtMs = System.currentTimeMillis();
    } catch (Exception e) {
      log.error("Could not load Apple signing keys: {}", e.getMessage());
      throw new IllegalStateException("Apple signing keys are unavailable", e);
    }
  }

  /** Overridable so tests do not call Apple. */
  protected String fetchKeysJson() throws Exception {
    HttpClient client = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(5)).build();
    HttpResponse<String> response =
        client.send(
            HttpRequest.newBuilder(URI.create(KEYS_URL)).timeout(Duration.ofSeconds(5)).build(),
            HttpResponse.BodyHandlers.ofString());
    if (response.statusCode() != 200) {
      throw new IllegalStateException("Apple keys responded " + response.statusCode());
    }
    return response.body();
  }

  static String sha256Hex(String value) {
    try {
      return HexFormat.of()
          .formatHex(
              MessageDigest.getInstance("SHA-256").digest(value.getBytes(StandardCharsets.UTF_8)));
    } catch (Exception e) {
      throw new IllegalStateException(e);
    }
  }
}
