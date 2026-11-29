package vn.edu.reservationservice.reservation.persistence;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.JpaSpecificationExecutor;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import vn.edu.reservationservice.reservation.ReservationStatus;

import java.time.LocalDateTime;

public interface ReservationRepository extends JpaRepository<ReservationEntity, Long>,
        JpaSpecificationExecutor<ReservationEntity> {

    @Query("""
            select case when count(reservation) > 0 then true else false end
            from ReservationEntity reservation
            where reservation.roomId = :roomId
              and reservation.status = :status
              and :startTime < reservation.endTime
              and :endTime > reservation.startTime
            """)
    boolean existsOverlappingReservation(
            @Param("roomId") Long roomId,
            @Param("status") ReservationStatus status,
            @Param("startTime") LocalDateTime startTime,
            @Param("endTime") LocalDateTime endTime
    );

    /**
     * Transaction-scoped PostgreSQL advisory lock keyed by roomId. Calling the
     * function in FROM guarantees it is executed and returns exactly one row,
     * so the void result is mapped to a plain 1. See RoomScheduleLock.
     */
    @Query(
            value = "select 1 from pg_advisory_xact_lock(:roomId)",
            nativeQuery = true
    )
    Integer acquireRoomScheduleLock(@Param("roomId") Long roomId);

    /**
     * Returns only external Room ids with an overlap. This lets the public
     * availability API avoid exposing another requester's reservation details.
     */
    @Query("""
            select distinct reservation.roomId
            from ReservationEntity reservation
            where reservation.roomId in :roomIds
              and reservation.status = :status
              and :startTime < reservation.endTime
              and :endTime > reservation.startTime
            """)
    java.util.List<Long> findConflictingRoomIds(
            @Param("roomIds") java.util.List<Long> roomIds,
            @Param("status") ReservationStatus status,
            @Param("startTime") LocalDateTime startTime,
            @Param("endTime") LocalDateTime endTime
    );
}
