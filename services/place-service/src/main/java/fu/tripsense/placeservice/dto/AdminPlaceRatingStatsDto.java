package fu.tripsense.placeservice.dto;

public record AdminPlaceRatingStatsDto(
    long totalRatedPlaces,
    double averageRating,
    long fiveStarCount,
    long fourStarCount,
    long threeStarCount,
    long twoStarCount,
    long oneStarCount,
    boolean cloudinaryBackedOnly) {}

