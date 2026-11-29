package vn.edu.roomservice.room;

import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.Pattern;

/**
 * TH3 partial update (PATCH). Every field is optional: a null field means
 * "keep the current value". Business rules are re-validated on the merged
 * result, so a PATCH can never produce a Room that PUT would reject.
 */
public record RoomPatchRequest(

        @Pattern(regexp = ".*\\S.*", message = "Mã phòng không được để trống")
        String code,

        @Pattern(regexp = ".*\\S.*", message = "Tên tòa không được để trống")
        String building,

        @Min(value = 0, message = "Tầng phải lớn hơn hoặc bằng 0")
        Integer floor,

        RoomType type,

        @Min(value = 1, message = "Sức chứa phải lớn hơn 0")
        Integer capacity,

        @Min(value = 0, message = "Tổng số máy không được âm")
        Integer totalComputers,

        @Min(value = 0, message = "Số máy hoạt động không được âm")
        Integer workingComputers,

        @Min(value = 0, message = "Số máy hỏng không được âm")
        Integer brokenComputers,

        RoomStatus status
) {

    boolean isEmpty() {
        return code == null && building == null && floor == null && type == null
                && capacity == null && totalComputers == null && workingComputers == null
                && brokenComputers == null && status == null;
    }
}
