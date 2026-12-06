package fu.tripsense.placeservice.controller;

import fu.tripsense.placeservice.dto.ApiResponse;
import fu.tripsense.placeservice.service.RouteMatrixService;
import java.util.List;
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
@RequestMapping("/api/places/internal/route-matrix")
@RequiredArgsConstructor
public class InternalRouteMatrixController {

  private final RouteMatrixService routeMatrixService;

  public record Request(
      String profile, List<RouteMatrixService.Point> sources, RouteMatrixService.Point destination) {}

  @PostMapping
  public ResponseEntity<ApiResponse<RouteMatrixService.Result>> compute(
      @RequestBody Request request) {
    return ResponseEntity.ok(
        ApiResponse.ok(
            routeMatrixService.compute(request.profile(), request.sources(), request.destination())));
  }
}
