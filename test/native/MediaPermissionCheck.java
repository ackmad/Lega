import com.mycleaningmemories.my_cleaning_memories.MediaPermissionPolicy;

class MediaPermissionCheck {
    static void check(boolean expected, boolean actual) {
        if (expected != actual) throw new AssertionError(expected + " != " + actual);
    }

    public static void main(String[] args) {
        check(true, MediaPermissionPolicy.INSTANCE.shouldOpenSettings("denied", true, false));
        check(false, MediaPermissionPolicy.INSTANCE.shouldOpenSettings("denied", false, false));
        check(false, MediaPermissionPolicy.INSTANCE.shouldOpenSettings("denied", true, true));
        check(false, MediaPermissionPolicy.INSTANCE.shouldOpenSettings("partial", true, false));
        check(false, MediaPermissionPolicy.INSTANCE.shouldOpenSettings("full", true, false));
        System.out.println("PASS: media permission retry and permanent-denial settings policy");
    }
}
