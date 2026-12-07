package fu.tripsense.placeservice.controller;

import fu.tripsense.placeservice.dto.ApiResponse;
import fu.tripsense.placeservice.service.RouteDirectionsService;
import fu.tripsense.placeservice.service.RouteMatrixService;
import lombok.RequiredArgsConstructor;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * Service-to-service only: the gateway blocks {@code /api/places/internal/**} from the outside.
 * Carries coordinates and nothing else (no user, trip or name).
 */
@RestController
@RequestMapping("/api/places/internal/route")
@RequiredArgsConstructor
public class InternalRouteDirectionsController {

  private final RouteDirectionsService routeDirectionsService;

  public record Request(
      String profile,
      RouteMatrixService.Point origin,
      RouteMatrixService.Point destination,
      Integer headingDeg) {}

  @PostMapping
  public ResponseEntity<ApiResponse<RouteDirectionsService.Result>> route(
      @RequestBody Request request) {
    return ResponseEntity.ok(
        ApiResponse.ok(
            routeDirectionsService.route(
                request.profile(),
                request.origin(),
                request.destination(),
                request.headingDeg())));
  }
}
