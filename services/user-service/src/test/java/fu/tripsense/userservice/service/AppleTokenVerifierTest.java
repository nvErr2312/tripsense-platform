package fu.tripsense.userservice.service;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.SignatureAlgorithm;
import java.security.KeyPair;
import java.security.KeyPairGenerator;
import java.security.interfaces.RSAPublicKey;
import java.util.Base64;
import java.util.Date;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.security.authentication.BadCredentialsException;
import org.springframework.test.util.ReflectionTestUtils;

class AppleTokenVerifierTest {

  private static final String BUNDLE = "com.tripsense.travel";
  private static final String NONCE = "raw-nonce-123";

  private KeyPair pair;
  private AppleTokenVerifier verifier;

  @BeforeEach
  void setUp() throws Exception {
    KeyPairGenerator gen = KeyPairGenerator.getInstance("RSA");
    gen.initialize(2048);
    pair = gen.generateKeyPair();
    RSAPublicKey pub = (RSAPublicKey) pair.getPublic();
    String n = Base64.getUrlEncoder().withoutPadding().encodeToString(unsigned(pub.getModulus().toByteArray()));
    String e = Base64.getUrlEncoder().withoutPadding().encodeToString(unsigned(pub.getPublicExponent().toByteArray()));
    String json = "{\"keys\":[{\"kty\":\"RSA\",\"kid\":\"k1\",\"n\":\"" + n + "\",\"e\":\"" + e + "\"}]}";
    verifier =
        new AppleTokenVerifier() {
          @Override
          protected String fetchKeysJson() {
            return json;
          }
        };
    ReflectionTestUtils.setField(verifier, "clientIds", BUNDLE + ",other.app");
  }

  private static byte[] unsigned(byte[] b) {
    if (b.length > 1 && b[0] == 0) {
      byte[] r = new byte[b.length - 1];
      System.arraycopy(b, 1, r, 0, r.length);
      return r;
    }
    return b;
  }

  private String token(String aud, String iss, String nonceHash, long expiresInMs, String kid) {
    return Jwts.builder()
        .setHeaderParam("kid", kid)
        .setIssuer(iss)
        .setAudience(aud)
        .setSubject("apple-sub-1")
        .claim("email", "a@privaterelay.appleid.com")
        .claim("email_verified", "true")
        .claim("nonce", nonceHash)
        .setIssuedAt(new Date())
        .setExpiration(new Date(System.currentTimeMillis() + expiresInMs))
        .signWith(pair.getPrivate(), SignatureAlgorithm.RS256)
        .compact();
  }

  private String valid() {
    return token(BUNDLE, AppleTokenVerifier.ISSUER, AppleTokenVerifier.sha256Hex(NONCE), 60_000, "k1");
  }

  @Test
  @DisplayName("accepts a valid token and reads subject and verified email")
  void acceptsValid() {
    var id = verifier.verify(valid(), NONCE);
    assertThat(id.subject()).isEqualTo("apple-sub-1");
    assertThat(id.email()).isEqualTo("a@privaterelay.appleid.com");
    assertThat(id.emailVerified()).isTrue();
  }

  @Test
  @DisplayName("rejects wrong audience, issuer, nonce, expiry and unknown key")
  void rejectsBad() {
    String hash = AppleTokenVerifier.sha256Hex(NONCE);
    assertThatThrownBy(() -> verifier.verify(token("evil.app", AppleTokenVerifier.ISSUER, hash, 60_000, "k1"), NONCE))
        .isInstanceOf(BadCredentialsException.class);
    assertThatThrownBy(() -> verifier.verify(token(BUNDLE, "https://evil.example", hash, 60_000, "k1"), NONCE))
        .isInstanceOf(BadCredentialsException.class);
    assertThatThrownBy(() -> verifier.verify(valid(), "another-nonce"))
        .isInstanceOf(BadCredentialsException.class);
    assertThatThrownBy(() -> verifier.verify(token(BUNDLE, AppleTokenVerifier.ISSUER, hash, -120_000, "k1"), NONCE))
        .isInstanceOf(BadCredentialsException.class);
    assertThatThrownBy(() -> verifier.verify(token(BUNDLE, AppleTokenVerifier.ISSUER, hash, 60_000, "nope"), NONCE))
        .isInstanceOf(BadCredentialsException.class);
  }

  @Test
  @DisplayName("rejects when no client id is configured")
  void rejectsWhenNotConfigured() {
    ReflectionTestUtils.setField(verifier, "clientIds", "");
    assertThatThrownBy(() -> verifier.verify(valid(), NONCE))
        .isInstanceOf(BadCredentialsException.class)
        .hasMessageContaining("not configured");
  }
}
