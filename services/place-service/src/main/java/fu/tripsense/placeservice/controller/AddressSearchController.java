package fu.tripsense.placeservice.controller;

import fu.tripsense.placeservice.dto.ApiResponse;
import fu.tripsense.placeservice.service.AddressSearchService;
import java.util.List;
import lombok.RequiredArgsConstructor;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

/**
 * Address search for placing a meeting flag. Two segments after {@code /api/places} on purpose: the
 * security rules leave single-segment GET paths public, and these must need a signed-in user because
 * every call spends MapVina quota.
 */
@RestController
@RequestMapping("/api/places/address")
@RequiredArgsConstructor
public class AddressSearchController {

  private final AddressSearchService addressSearchService;

  @GetMapping("/suggestions")
  public ResponseEntity<ApiResponse<List<AddressSearchService.Suggestion>>> suggestions(
      @RequestParam(name = "q", required = false) String query,
      @RequestParam(name = "lat", required = false) Double lat,
      @RequestParam(name = "lng", required = false) Double lng) {
    return ResponseEntity.ok(ApiResponse.ok(addressSearchService.suggest(query, lat, lng)));
  }

  @GetMapping("/resolve")
  public ResponseEntity<ApiResponse<AddressSearchService.ResolvedAddress>> resolve(
      @RequestParam(name = "placeId", required = false) String placeId) {
    return ResponseEntity.ok(ApiResponse.ok(addressSearchService.resolve(placeId)));
  }
}
