# Mobile audit backend fixes

STATUS: WAITING_FOR_HUMAN_APPROVAL

Three backend defects found while auditing the mobile redesign
([redesign-mobile-app-audit.md](./redesign-mobile-app-audit.md)). Each was traced to source and, where
possible, confirmed against the local containers. No source has been changed.

## Scope

| # | Symptom in the app | Owner | Root cause |
|---|---|---|---|
| 1 | Support → "My support requests" shows not found | `services/api-gateway` | The trip-service route lists `/api/partner-support-cases/**` but not `/api/me/partner-support-cases`. The controller already serves it. |
| 2 | Place reviews fail with 500 (`ClassCastException`, `Object[]` to `Number`) | `services/social-service` | `PlaceReviewRepository.summarize` returns `Object[]` for a one-row, two-column JPQL query. Spring Data wraps the row, so `aggregate[0]` is the row itself, not the count (`PlaceReviewService.java:63`). |
| 3 | Saved tab is empty while the collection says "1 place" | `services/place-service` | The only saved place (`seed-6`) is `ARCHIVED`. `getSnapshots` drops archived places, so `listSaved` returns nothing, but `countByOwnerUserIdAndCollectionId` still counts the membership. |

Out of scope: any mobile or web UI change, any new endpoint, any schema change.

## Changes

### 1. Gateway route

`GatewayRoutesConfig.java`, trip-service route: add `"/api/me/partner-support-cases"` next to
`"/api/partner-support-cases/**"`. The controller already requires the authenticated user and filters by
owner, so no new exposure.

### 2. Review summary projection

Replace the `Object[]` return with a projection:

```java
interface ReviewSummary {
  long getCount();
  double getAverage();
}

@Query("select count(r) as count, coalesce(avg(r.rating), 0) as average from PlaceReview r "
    + "where r.placeRef = :placeRef and r.status = 'PUBLISHED' and r.deletedAt is null")
ReviewSummary summarize(@Param("placeRef") String placeRef);
```

`PlaceReviewService.list` reads `summary.getCount()` and `summary.getAverage()`. Check other callers of
`summarize` and update them the same way.

### 3. Saved count vs archived places (needs a product decision)

| Option | Effect | Change |
|---|---|---|
| A (recommended) | Archived places disappear from the list and from the count. | Collection counts are computed from memberships whose place is not `ARCHIVED` (same service, same Mongo database). |
| B | Archived places stay visible with an "unavailable" label. | `listSaved` returns them with `unavailable: true`; mobile and web render the label. Wider change. |

A keeps the fix inside place-service. B keeps the user's saved data visible but touches both clients.

## Security

No new endpoints. Route 1 reuses the existing owner-filtered controller. No secrets or client changes.

## Tests

- Gateway: route test that `/api/me/partner-support-cases` reaches trip-service.
- social-service: repository or service test for `list` with zero reviews and with two reviews (count and
  rounded average).
- place-service: test that a collection holding one archived place reports count 0 and an empty saved page
  (option A).

## Risks

- Projection aliases must match getter names, or Spring Data returns nulls. The service test covers this.
- Option A changes counts users already see. Archived seed data is the only known case locally.
