import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/gateway_client.dart';
import '../../../core/network/json_read.dart';

/// Trip planning brief the assistant collects (where / when / who / budget).
class PlanningBrief {
  const PlanningBrief({
    required this.version,
    required this.status,
    this.destination,
    this.startDate,
    this.endDate,
    this.adults,
    this.children,
    this.budgetAmount,
    this.flexibleBudget = false,
  });

  final int version;

  /// COLLECTING, READY, CREATING_TRIP, TRIP_LINKED, FAILED_RETRYABLE...
  final String status;
  final String? destination;
  final DateTime? startDate;
  final DateTime? endDate;
  final int? adults;
  final int? children;
  final num? budgetAmount;
  final bool flexibleBudget;

  bool get isActive =>
      status == 'COLLECTING' ||
      status == 'READY' ||
      status == 'FAILED_RETRYABLE' ||
      status == 'CREATING_TRIP';
  bool get canRetry => status == 'FAILED_RETRYABLE';
}

class PlanningBriefPatch {
  const PlanningBriefPatch({
    this.destination,
    this.startDate,
    this.endDate,
    this.adults,
    this.children,
    this.budgetAmount,
    this.flexibleBudget = false,
  });

  final String? destination;
  final DateTime? startDate;
  final DateTime? endDate;
  final int? adults;
  final int? children;
  final num? budgetAmount;
  final bool flexibleBudget;
}

class PlanningBriefRepository {
  PlanningBriefRepository(this._dio);

  final Dio _dio;

  String _path(String chatId) =>
      '/api/ai/chats/${Uri.encodeComponent(chatId)}/planning-brief';

  Future<PlanningBrief?> load(String chatId) => guardApi(() async {
    final response = await _dio.get<Map<String, dynamic>>(_path(chatId));
    final state = readMap(response.data?['state']);
    if (state == null) return null;
    final brief = readMap(state['brief']);
    final when = readMap(brief?['when']);
    final who = readMap(brief?['who']);
    final budget = readMap(brief?['budget']);
    return PlanningBrief(
      version: readInt(state['version']) ?? 0,
      status: readString(state['status']),
      destination: readText(readMap(brief?['where'])?['destinationText']),
      startDate: readDate(when?['startDate']),
      endDate: readDate(when?['endDate']),
      adults: readInt(who?['adults']),
      children: readInt(who?['children']),
      budgetAmount: budget?['amount'] is num ? budget!['amount'] as num : null,
      flexibleBudget: budget?['mode'] == 'FLEXIBLE',
    );
  });

  Future<void> patch(
    String chatId,
    PlanningBrief current,
    PlanningBriefPatch p,
  ) => guardApi(
    () => _dio.patch<Object?>(
      _path(chatId),
      data: {
        'expectedVersion': current.version,
        'patch': {
          if (p.destination != null && p.destination!.trim().isNotEmpty)
            'where': {'destinationText': p.destination!.trim()},
          if (p.startDate != null && p.endDate != null)
            'when': {
              'type': 'dates',
              'startDate': formatApiDate(p.startDate!),
              'endDate': formatApiDate(p.endDate!),
            },
          if (p.adults != null)
            'who': {
              'adults': p.adults,
              'children': p.children ?? 0,
              'infants': 0,
              'pets': 0,
            },
          if (p.flexibleBudget)
            'budget': {'mode': 'FLEXIBLE'}
          else if (p.budgetAmount != null)
            'budget': {
              'mode': 'TOTAL',
              'amount': p.budgetAmount,
              'currency': 'VND',
            },
        },
      },
    ),
  );

  Future<void> cancel(String chatId) =>
      guardApi(() => _dio.post<Object?>('${_path(chatId)}/cancel'));

  Future<void> retry(String chatId) =>
      guardApi(() => _dio.post<Object?>('${_path(chatId)}/retry'));
}

final planningBriefRepositoryProvider = Provider<PlanningBriefRepository>(
  (ref) => PlanningBriefRepository(ref.watch(gatewayClientProvider)),
);

/// The planning brief of one chat; refreshed after each assistant reply.
final planningBriefProvider = FutureProvider.autoDispose
    .family<PlanningBrief?, String>(
      (ref, chatId) => ref.read(planningBriefRepositoryProvider).load(chatId),
      retry: (_, _) => null,
    );
