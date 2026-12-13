package fu.tripsense.tripservice.expense.repository;

import fu.tripsense.tripservice.expense.entity.TripExpenseShare;
import java.util.Collection;
import java.util.List;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface TripExpenseShareRepository
    extends JpaRepository<TripExpenseShare, TripExpenseShare.Id> {

  List<TripExpenseShare> findByIdExpenseId(UUID expenseId);

  List<TripExpenseShare> findByIdExpenseIdIn(Collection<UUID> expenseIds);

  @Modifying
  @Query("DELETE FROM TripExpenseShare s WHERE s.id.expenseId = :expenseId")
  void deleteByExpenseId(@Param("expenseId") UUID expenseId);

  boolean existsByIdParticipantId(UUID participantId);
}
