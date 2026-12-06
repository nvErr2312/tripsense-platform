package fu.tripsense.tripservice.dto.response;

/** Deterministic classification comparing estimated partner cost against trip budget. */
public enum BudgetFitTier {
  FLEXIBLE,
  VALUE_PICK,
  WITHIN_BUDGET,
  UPGRADE_OPTION
}
