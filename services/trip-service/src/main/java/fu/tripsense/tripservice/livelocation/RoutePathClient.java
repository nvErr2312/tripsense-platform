package fu.tripsense.tripservice.livelocation;

import fu.tripsense.tripservice.livelocation.RouteMatrixClient.LatLng;
import java.util.List;

/**
 * The road route from one point to another. Carries coordinates only: never a user, trip or name.
 */
public interface RoutePathClient {

  /** [path] holds {@code [lng, lat]} pairs, at most 80. */
  record RoutePath(double distanceM, double durationS, List<List<Double>> path) {}

  /**
   * @param headingDeg the way the traveler is moving (0-359), or null; a route that starts that
   *     way is preferred
   * @return the route, or null when the points cannot be joined by road
   * @throws RuntimeException when the route service cannot answer in time
   */
  RoutePath route(String profile, LatLng origin, LatLng destination, Integer headingDeg);
}
