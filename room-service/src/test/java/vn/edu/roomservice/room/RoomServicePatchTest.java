package vn.edu.roomservice.room;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.InjectMocks;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import vn.edu.roomservice.persistence.RoomEntity;
import vn.edu.roomservice.persistence.RoomRepository;

import java.util.Optional;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

@ExtendWith(MockitoExtension.class)
class RoomServicePatchTest {

    @Mock
    private RoomRepository roomRepository;

    @InjectMocks
    private RoomService roomService;

    private RoomEntity labA301() {
        return new RoomEntity("A301", "A", 3, RoomType.LAB, 45, 45, 42, 3, RoomStatus.AVAILABLE);
    }

    @Test
    void patch_changesOnlySuppliedFields() {
        when(roomRepository.findById(1L)).thenReturn(Optional.of(labA301()));
        when(roomRepository.existsByCodeIgnoreCaseAndIdNot(anyString(), anyLong())).thenReturn(false);
        when(roomRepository.save(any(RoomEntity.class))).thenAnswer(call -> call.getArgument(0));

        Room patched = roomService.patchRoom(1L, new RoomPatchRequest(
                null, null, null, null, null, null, null, null, RoomStatus.MAINTENANCE
        ));

        assertEquals(RoomStatus.MAINTENANCE, patched.status());
        assertEquals("A301", patched.code());
        assertEquals(45, patched.capacity());
        assertEquals(42, patched.workingComputers());
    }

    @Test
    void patch_revalidatesMergedComputerCounts() {
        when(roomRepository.findById(1L)).thenReturn(Optional.of(labA301()));
        when(roomRepository.existsByCodeIgnoreCaseAndIdNot(anyString(), anyLong())).thenReturn(false);

        // 44 working + 3 broken > 45 total: PATCH must be rejected exactly like PUT.
        assertThrows(IllegalArgumentException.class, () -> roomService.patchRoom(1L, new RoomPatchRequest(
                null, null, null, null, null, null, 44, null, null
        )));
        verify(roomRepository, never()).save(any(RoomEntity.class));
    }

    @Test
    void patch_withoutAnyField_isBadRequest() {
        assertThrows(IllegalArgumentException.class, () -> roomService.patchRoom(1L, new RoomPatchRequest(
                null, null, null, null, null, null, null, null, null
        )));
    }

    @Test
    void patch_unknownRoom_isNotFound() {
        when(roomRepository.findById(99L)).thenReturn(Optional.empty());

        assertThrows(RoomNotFoundException.class, () -> roomService.patchRoom(99L, new RoomPatchRequest(
                null, null, null, null, 30, null, null, null, null
        )));
    }
}
