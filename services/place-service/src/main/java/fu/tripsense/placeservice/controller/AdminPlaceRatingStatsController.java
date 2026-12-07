package fu.tripsense.placeservice.controller;

import fu.tripsense.placeservice.dto.AdminPlaceRatingStatsDto;
import fu.tripsense.placeservice.dto.ApiResponse;
import fu.tripsense.placeservice.service.AdminPlaceRatingStatsService;
import lombok.RequiredArgsConstructor;
import org.springframework.http.CacheControl;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/places/admin")
@RequiredArgsConstructor
public class AdminPlaceRatingStatsController {

  private final AdminPlaceRatingStatsService ratingStatsService;

  @GetMapping("/rating-stats")
  public ResponseEntity<ApiResponse<AdminPlaceRatingStatsDto>> getRatingStats() {
    return ResponseEntity.ok()
        .cacheControl(CacheControl.noStore())
        .body(ApiResponse.ok(ratingStatsService.getRatingStats()));
  }
}

