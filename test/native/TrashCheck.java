import static com.mycleaningmemories.my_cleaning_memories.TrashStoreKt.*;
import static com.mycleaningmemories.my_cleaning_memories.TrashAnswer.*;
import java.util.Collections;
import java.util.List;

class TrashCheck {
    static void check(boolean value) {
        if (!value) throw new AssertionError();
    }

    public static void main(String[] args) {
        check(trashStatus(APPROVED,true).equals("trashed"));
        check(trashStatus(APPROVED,false).equals("failed"));
        check(trashStatus(APPROVED,null).equals("unknown"));
        check(trashStatus(CANCELLED,null).equals("cancelled"));
        check(trashStatus(CANCELLED,true).equals("unknown"));
        check(trashStatus(LOST,true).equals("trashed"));
        check(trashStatus(LOST,false).equals("unknown"));
        check(trashStatus(LOST,null).equals("unknown"));
        check(trashStatus(NOT_LAUNCHED,null).equals("failed"));
        var verified = Collections.nCopies(40,"trashed");
        check(mayContinue(APPROVED,verified));
        check(!mayContinue(APPROVED,List.of()));
        check(!mayContinue(APPROVED,List.of("trashed","unknown")));
        check(!mayContinue(APPROVED,List.of("failed")));
        check(!mayContinue(CANCELLED,verified));
        check(!mayContinue(LOST,verified));
        System.out.println("15 trash outcome and batch checks passed");
    }
}
