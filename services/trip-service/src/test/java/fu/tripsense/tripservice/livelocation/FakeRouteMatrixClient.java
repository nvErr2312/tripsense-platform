package fu.tripsense.tripservice.livelocation;

import java.util.ArrayList;
import java.util.List;

/** Records every call and answers from a script; can be told to fail. */
class FakeRouteMatrixClient implements RouteMatrixClient {

  record Call(String profile, List<LatLng> sources, LatLng destination) {}

  final List<Call> calls = new ArrayList<>();
  boolean fail;
  /** Distances in metres per source; null entries mean "not routable". */
  List<Double> distances;
  List<Double> durations;

  @Override
  public RouteMatrix compute(String profile, List<LatLng> sources, LatLng destination) {
    calls.add(new Call(profile, List.copyOf(sources), destination));
    if (fail) {
      throw new IllegalStateException("route service down");
    }
    List<Double> d = distances != null ? distances : new ArrayList<>();
    List<Double> t = durations != null ? durations : new ArrayList<>();
    if (distances == null) {
      for (int i = 0; i < sources.size(); i++) {
        d.add(1000.0 * (i + 1));
        t.add(100.0 * (i + 1));
      }
    }
    return new RouteMatrix(d, t);
  }
}
