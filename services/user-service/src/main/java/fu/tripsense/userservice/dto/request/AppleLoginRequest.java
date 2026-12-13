package fu.tripsense.userservice.dto.request;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

/** Sign in with Apple: the identity token plus the raw nonce the app hashed for Apple. */
public record AppleLoginRequest(
    @NotBlank(message = "Apple identity token is required") String identityToken,
    @NotBlank(message = "Nonce is required") @Size(max = 256) String nonce,
    // Apple sends the name only the first time the user authorizes the app.
    @Size(max = 80) String givenName,
    @Size(max = 80) String familyName) {}
