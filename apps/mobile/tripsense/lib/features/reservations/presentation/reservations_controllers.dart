import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../collections/presentation/collections_controller.dart'
    show signedInUserIdProvider;
import '../data/reservations_repository_impl.dart';
import '../domain/reservations.dart';

ReservationsRepository _repo(Ref ref) =>
    ref.read(reservationsRepositoryProvider);

Future<List<T>> _ifSignedIn<T>(Ref ref, Future<List<T>> Function() load) =>
    ref.watch(signedInUserIdProvider) == null ? Future.value(const []) : load();

final hotelBookingsProvider = FutureProvider.autoDispose<List<HotelBooking>>(
  (ref) => _ifSignedIn(ref, _repo(ref).hotelBookings),
  retry: (_, _) => null,
);

final hotelBookingProvider = FutureProvider.autoDispose
    .family<HotelBooking, String>(
      (ref, id) => _repo(ref).hotelBooking(id),
      retry: (_, _) => null,
    );

final myRestaurantRequestsProvider =
    FutureProvider.autoDispose<List<RestaurantRequest>>(
      (ref) => _ifSignedIn(ref, _repo(ref).myRestaurantRequests),
      retry: (_, _) => null,
    );

final myInquiriesProvider = FutureProvider.autoDispose<List<GuideInquiry>>(
  (ref) => _ifSignedIn(ref, _repo(ref).myInquiries),
  retry: (_, _) => null,
);

final inquiryProvider = FutureProvider.autoDispose.family<GuideInquiry, String>(
  (ref, id) => _repo(ref).inquiry(id),
  retry: (_, _) => null,
);

final myRentalsProvider = FutureProvider.autoDispose<List<RentalBooking>>(
  (ref) => _ifSignedIn(ref, _repo(ref).myRentals),
  retry: (_, _) => null,
);

final supportCasesProvider = FutureProvider.autoDispose<List<SupportCase>>(
  (ref) => _ifSignedIn(ref, _repo(ref).supportCases),
  retry: (_, _) => null,
);

final restaurantsProvider = FutureProvider.autoDispose
    .family<List<RestaurantListing>, String>(
      (ref, query) => _repo(ref).restaurants(query: query),
      retry: (_, _) => null,
    );

final restaurantProvider = FutureProvider.autoDispose
    .family<RestaurantListing, String>(
      (ref, id) => _repo(ref).restaurant(id),
      retry: (_, _) => null,
    );

final guidesProvider = FutureProvider.autoDispose
    .family<List<GuideProfile>, GuideFilter>(
      (ref, filter) => _repo(ref).guides(filter: filter),
      retry: (_, _) => null,
    );

final guideTaxonomyProvider = FutureProvider.autoDispose<GuideTaxonomy>(
  (ref) => _repo(ref).guideTaxonomy(),
  retry: (_, _) => null,
);

final guideProvider = FutureProvider.autoDispose.family<GuideProfile, String>(
  (ref, id) => _repo(ref).guide(id),
  retry: (_, _) => null,
);

final rentalItemsProvider = FutureProvider.autoDispose
    .family<List<RentalItem>, String>(
      (ref, query) => _repo(ref).rentalItems(query: query),
      retry: (_, _) => null,
    );
