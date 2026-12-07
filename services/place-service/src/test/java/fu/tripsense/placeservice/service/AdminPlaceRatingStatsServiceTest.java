package fu.tripsense.placeservice.service;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

import fu.tripsense.placeservice.domain.model.Place;
import fu.tripsense.placeservice.dto.AdminPlaceRatingStatsDto;
import java.util.List;
import org.bson.Document;
import org.junit.jupiter.api.Test;
import org.springframework.data.mongodb.core.MongoTemplate;
import org.springframework.data.mongodb.core.aggregation.Aggregation;
import org.springframework.data.mongodb.core.aggregation.AggregationResults;

class AdminPlaceRatingStatsServiceTest {

  @Test
  void summarizesStarBucketsAndAverageRating() {
    MongoTemplate mongoTemplate = mock(MongoTemplate.class);
    AdminPlaceRatingStatsService service = new AdminPlaceRatingStatsService(mongoTemplate);

    List<Document> docs =
        List.of(
            new Document("_id", 5).append("count", 10L).append("ratingSum", 47.0),
            new Document("_id", 4).append("count", 5L).append("ratingSum", 20.5),
            new Document("_id", 3).append("count", 2L).append("ratingSum", 6.0),
            new Document("_id", 2).append("count", 1L).append("ratingSum", 2.0),
            new Document("_id", 1).append("count", 0L).append("ratingSum", 0.0));

    @SuppressWarnings("unchecked")
    AggregationResults<Document> results = mock(AggregationResults.class);
    when(results.getMappedResults()).thenReturn(docs);
    when(mongoTemplate.aggregate(any(Aggregation.class), eq(Place.class), eq(Document.class)))
        .thenReturn(results);

    AdminPlaceRatingStatsDto stats = service.getRatingStats();

    assertThat(stats.totalRatedPlaces()).isEqualTo(18L);
    assertThat(stats.fiveStarCount()).isEqualTo(10L);
    assertThat(stats.fourStarCount()).isEqualTo(5L);
    assertThat(stats.threeStarCount()).isEqualTo(2L);
    assertThat(stats.twoStarCount()).isEqualTo(1L);
    assertThat(stats.oneStarCount()).isZero();
    // 75.5 / 18 = 4.1944... -> 4.19
    assertThat(stats.averageRating()).isEqualTo(4.19);
    assertThat(stats.cloudinaryBackedOnly()).isTrue();
  }

  @Test
  void returnsZerosWhenNoCloudinaryRatedPlacesExist() {
    MongoTemplate mongoTemplate = mock(MongoTemplate.class);
    AdminPlaceRatingStatsService service = new AdminPlaceRatingStatsService(mongoTemplate);

    @SuppressWarnings("unchecked")
    AggregationResults<Document> results = mock(AggregationResults.class);
    when(results.getMappedResults()).thenReturn(List.of());
    when(mongoTemplate.aggregate(any(Aggregation.class), eq(Place.class), eq(Document.class)))
        .thenReturn(results);

    AdminPlaceRatingStatsDto stats = service.getRatingStats();

    assertThat(stats.totalRatedPlaces()).isZero();
    assertThat(stats.averageRating()).isZero();
    assertThat(stats.fiveStarCount()).isZero();
    assertThat(stats.fourStarCount()).isZero();
    assertThat(stats.threeStarCount()).isZero();
    assertThat(stats.twoStarCount()).isZero();
    assertThat(stats.oneStarCount()).isZero();
    assertThat(stats.cloudinaryBackedOnly()).isTrue();
  }
}

