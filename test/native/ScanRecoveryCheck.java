import com.mycleaningmemories.my_cleaning_memories.ScanRecoveryAction;
import com.mycleaningmemories.my_cleaning_memories.ScanRecoveryPolicy;
import com.mycleaningmemories.my_cleaning_memories.ScanProgress;
import com.mycleaningmemories.my_cleaning_memories.ScanSource;
import com.mycleaningmemories.my_cleaning_memories.ScanPrefixIdentity;
import java.util.List;

class ScanRecoveryCheck {
    static void check(ScanRecoveryAction expected, String saved, String requested, String state,
                      String control, boolean low, boolean notifications) {
        var actual = ScanRecoveryPolicy.INSTANCE.decide(saved, requested, state, control, low, notifications);
        if (actual != expected) throw new AssertionError(actual + " != " + expected);
    }

    public static void main(String[] args) {
        var source = new ScanSource("primary", false, "v1", 8, 300, false);
        var checkpoint = new ScanProgress("session", "running", List.of(source), 300, 0);
        check(ScanRecoveryAction.RESUME, checkpoint.getSession(), "session", checkpoint.getState(),
              null, false, true);
        if (checkpoint.getNext().getLastId() != 300 ||
            !Long.valueOf(300).equals(checkpoint.response().get("processed"))) throw new AssertionError();
        check(ScanRecoveryAction.UNAVAILABLE, null, null, null, null, false, true);
        check(ScanRecoveryAction.UNAVAILABLE, "other", "session", "running", null, false, true);
        check(ScanRecoveryAction.UNAVAILABLE, "session", "session", "unknown", null, false, true);
        check(ScanRecoveryAction.SETTLE_PAUSE, "session", "session", "running", "pause", false, true);
        check(ScanRecoveryAction.SETTLE_PAUSE, "session", "session", "pause_requested", null, false, true);
        check(ScanRecoveryAction.KEEP_PAUSED, "session", "session", "paused", null, false, true);
        check(ScanRecoveryAction.CANCEL, "session", "session", "running", "cancel", false, true);
        check(ScanRecoveryAction.CANCEL, "session", "session", "cancel_requested", null, false, true);
        check(ScanRecoveryAction.FINISHED, "session", "session", "complete", null, false, true);
        check(ScanRecoveryAction.LOW_BATTERY, "session", "session", "running", null, true, true);
        check(ScanRecoveryAction.NO_NOTIFICATIONS, "session", "session", "running", null, false, false);
        var legacy = new ScanPrefixIdentity("fixture", "folder", "image/jpeg",
            20L, 100L, null, 40L, 50L, 0L);
        checkIdentity(legacy.matchesLegacy(legacy));
        checkIdentity(!legacy.matchesLegacy(new ScanPrefixIdentity("fixture", "folder", "image/jpeg",
            21L, 100L, null, 40L, 50L, 0L)));
        var unverified = new ScanPrefixIdentity("fixture", null, null, 20L, null, null, null, null, null);
        checkIdentity(!unverified.matchesLegacy(unverified));
        System.out.println("PASS: sticky recovery, session identity, pause, cancel, battery and notification gates");
    }

    static void checkIdentity(boolean condition) {
        if (!condition) throw new AssertionError("Legacy identity mismatch");
    }
}
