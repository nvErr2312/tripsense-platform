package fu.tripsense.tripservice.livelocation;

import fu.tripsense.tripservice.dto.response.ApiResponse;
import fu.tripsense.tripservice.livelocation.LiveLocationDtos.RoutesResponse;
import fu.tripsense.tripservice.security.CurrentUserProvider;
import java.util.UUID;
import lombok.RequiredArgsConstructor;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/** Routes of the sharing members to the meetup flag. The user always comes from the JWT. */
@RestController
@RequestMapping("/api/trips/{tripId}/live-location/routes")
@RequiredArgsConstructor
public class LiveRouteController {

  private final RoutePathService service;
  private final CurrentUserProvider currentUserProvider;

  @GetMapping
  public ApiResponse<RoutesResponse> routes(@PathVariable UUID tripId) {
    return ApiResponse.success(service.routes(currentUserProvider.userId(), tripId));
  }
}
