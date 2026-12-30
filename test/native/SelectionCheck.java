import static com.mycleaningmemories.my_cleaning_memories.ReviewStoreKt.selectionBlock;
import java.util.Objects;

class SelectionCheck {
    static void expect(String code, String actual) {
        if (!Objects.equals(code, actual)) throw new AssertionError(code + " != " + actual);
    }

    public static void main(String[] args) {
        expect(null, selectionBlock("none", 0L, true, false, false));
        expect(null, selectionBlock("none", 0L, true, true, true));
        expect("favorite", selectionBlock("none", 1L, true, true, true));
        expect("protected", selectionBlock("save", 0L, true, true, true));
        expect("ambiguous", selectionBlock("ambiguous", 0L, true, false, false));
        expect("unverified", selectionBlock("none", null, true, false, false));
        expect("unverified", selectionBlock("none", 0L, false, true, true));
        expect("last_copy", selectionBlock("none", 0L, true, true, false));
        System.out.println("8 selection checks passed");
    }
}
