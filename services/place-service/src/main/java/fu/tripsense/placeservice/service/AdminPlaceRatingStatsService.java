package fu.tripsense.placeservice.service;

import fu.tripsense.placeservice.domain.model.Place;
import fu.tripsense.placeservice.domain.model.PlaceLifecycleStatus;
import fu.tripsense.placeservice.domain.model.PlaceMediaState;
import fu.tripsense.placeservice.dto.AdminPlaceRatingStatsDto;
import java.math.BigDecimal;
import java.math.RoundingMode;
import java.util.List;
import lombok.RequiredArgsConstructor;
import org.bson.Document;
import org.springframework.data.mongodb.core.MongoTemplate;
import org.springframework.data.mongodb.core.aggregation.Aggregation;
import org.springframework.data.mongodb.core.aggregation.AggregationOperation;
import org.springframework.data.mongodb.core.aggregation.AggregationResults;
import org.springframework.data.mongodb.core.aggregation.MatchOperation;
import org.springframework.data.mongodb.core.query.Criteria;
import org.springframework.stereotype.Service;

@Service
@RequiredArgsConstructor
public class AdminPlaceRatingStatsService {

  private final MongoTemplate mongoTemplate;

  public AdminPlaceRatingStatsDto getRatingStats() {
    Criteria activeFilter =
        new Criteria()
            .orOperator(
                Criteria.where("lifecycleStatus").is(PlaceLifecycleStatus.ACTIVE.name()),
                Criteria.where("lifecycleStatus").exists(false));

    Criteria cloudinaryBackedFilter =
        new Criteria()
            .orOperator(
                Criteria.where("photos").regex("res\\.cloudinary\\.com", "i"),
                Criteria.where("mediaState").is(PlaceMediaState.READY.name()));

    MatchOperation matchStage =
        Aggregation.match(
            new Criteria()
                .andOperator(
                    activeFilter, Criteria.where("rating").gt(0.0), cloudinaryBackedFilter));

    AggregationOperation projectStarBucket =
        context ->
            new Document(
                "$project",
                new Document("rating", 1)
                    .append(
                        "starBucket",
                        new Document(
                            "$switch",
                            new Document(
                                    "branches",
                                    List.of(
                                        new Document(
                                            "case",
                                            new Document("$gte", List.of("$rating", 4.5)))
                                            .append("then", 5),
                                        new Document(
                                            "case",
                                            new Document("$gte", List.of("$rating", 3.5)))
                                            .append("then", 4),
                                        new Document(
                                            "case",
                                            new Document("$gte", List.of("$rating", 2.5)))
                                            .append("then", 3),
                                        new Document(
                                            "case",
                                            new Document("$gte", List.of("$rating", 1.5)))
                                            .append("then", 2)))
                                .append("default", 1))));

    AggregationOperation groupByStar =
        Aggregation.group("starBucket").count().as("count").sum("rating").as("ratingSum");

    Aggregation aggregation =
        Aggregation.newAggregation(matchStage, projectStarBucket, groupByStar);

    AggregationResults<Document> results =
        mongoTemplate.aggregate(aggregation, Place.class, Document.class);

    return summarizeBuckets(results.getMappedResults());
  }

  static AdminPlaceRatingStatsDto summarizeBuckets(List<Document> bucketDocs) {
    long five = 0;
    long four = 0;
    long three = 0;
    long two = 0;
    long one = 0;
    double ratingSum = 0.0;

    for (Document doc : bucketDocs) {
      if (doc == null) continue;
      Number bucketNum = doc.get("_id", Number.class);
      Number countNum = doc.get("count", Number.class);
      Number sumNum = doc.get("ratingSum", Number.class);
      if (bucketNum == null || countNum == null) continue;

      long count = Math.max(0L, countNum.longValue());
      double sum = sumNum != null ? sumNum.doubleValue() : 0.0;
      ratingSum += sum;

      switch (bucketNum.intValue()) {
        case 5 -> five += count;
        case 4 -> four += count;
        case 3 -> three += count;
        case 2 -> two += count;
        case 1 -> one += count;
        default -> {
          // Ignore unexpected buckets
        }
      }
    }

    long total = five + four + three + two + one;
    double avg =
        total > 0
            ? BigDecimal.valueOf(ratingSum / total)
                .setScale(2, RoundingMode.HALF_UP)
                .doubleValue()
            : 0.0;

    return new AdminPlaceRatingStatsDto(total, avg, five, four, three, two, one, true);
  }
}
