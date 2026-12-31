import com.mycleaningmemories.my_cleaning_memories.ScanProgress;
import com.mycleaningmemories.my_cleaning_memories.ScanSource;
import com.mycleaningmemories.my_cleaning_memories.VolumeUnavailable;
import java.util.List;

class ScanResumeCheck {
    static void check(boolean condition) {
        if (!condition) throw new AssertionError();
    }

    public static void main(String[] args) throws Exception {
        var photos = new ScanSource("primary", false, "v1", 9, 250, true);
        var videos = new ScanSource("primary", true, "v1", 9, 42, false);
        var checkpoint = new ScanProgress("s", "paused", List.of(photos, videos), 200, 25);
        var currentPhotos = new ScanSource("primary", false, "v1", 9, -1, false);
        var currentVideos = new ScanSource("primary", true, "v1", 9, -1, false);
        check(checkpoint.changedSources(List.of(currentVideos, currentPhotos)).isEmpty());
        check(checkpoint.getNext().getLastId() == 42);
        check("video".equals(checkpoint.response().get("stage")));
        check(Boolean.FALSE.equals(checkpoint.response().get("ready")));
        check(Long.valueOf(200).equals(checkpoint.response().get("processed")));

        var changed = new ScanSource("primary", true, "v1", 10, -1, false);
        var reset = new ScanSource("primary", false, "v2", 9, -1, false);
        var added = new ScanSource("sd", false, "v1", 1, -1, false);
        check(checkpoint.changedSources(List.of(currentPhotos, changed)).equals(List.of(changed)));
        check(checkpoint.changedSources(List.of(reset, currentVideos, added)).equals(List.of(reset, added)));
        try {
            checkpoint.changedSources(List.of(currentPhotos));
            throw new AssertionError("Missing source accepted as complete");
        } catch (Exception missing) {
            if (!(missing instanceof VolumeUnavailable)) throw missing;
        }
        check(checkpoint.getNext().equals(videos));
        System.out.println("PASS: resume retains cursor, finds changed/new sources and blocks missing volumes");
    }
}
