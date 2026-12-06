package fu.tripsense.tripservice.livelocation;

import java.util.List;

/**
 * Road distance and travel time from several points to one destination. Carries coordinates only:
 * never a user, trip or name.
 */
public interface RouteMatrixClient {

  record LatLng(double lat, double lng) {}

  /** One entry per source, in order; null where that point could not be routed. */
  record RouteMatrix(List<Double> distancesM, List<Double> durationsS) {}

  /** @throws RuntimeException when the route service cannot answer in time */
  RouteMatrix compute(String profile, List<LatLng> sources, LatLng destination);
}
