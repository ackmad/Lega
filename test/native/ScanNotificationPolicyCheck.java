import com.mycleaningmemories.my_cleaning_memories.ScanNotificationPolicy;

class ScanNotificationPolicyCheck {
    static void check(boolean expected, boolean actual) {
        if (expected != actual) throw new AssertionError(expected + " != " + actual);
    }

    public static void main(String[] args) {
        check(true, ScanNotificationPolicy.mayStart(30,false,true,true));
        check(true, ScanNotificationPolicy.mayStart(32,false,true,true));
        check(false, ScanNotificationPolicy.mayStart(33,false,true,true));
        check(false, ScanNotificationPolicy.mayStart(34,true,false,true));
        check(false, ScanNotificationPolicy.mayStart(36,true,true,false));
        check(true, ScanNotificationPolicy.mayStart(36,true,true,true));
        check(true, "Foto".equals(ScanNotificationPolicy.stage("media","image")));
        check(true, "Folder dan dokumen lokal".equals(
            ScanNotificationPolicy.stage("documents",null)));
        check(true, "com.mycleaningmemories.action.PAUSE_SCAN".equals(ScanNotificationPolicy.control("pause")));
        check(true, "com.mycleaningmemories.action.CANCEL_SCAN".equals(ScanNotificationPolicy.control("cancel")));
        check(true, ScanNotificationPolicy.control("delete") == null);
        String path = "/private/rahasia.pdf";
        for (boolean mask : new boolean[]{true,false}) {
            check(true, "OCR lokal · 2 dari 8 diperiksa".equals(
                ScanNotificationPolicy.progressText("media",java.util.Map.of(
                    "mask",mask,"item",path,"stage","receipts","ocrChecked",2,"ocrTotal",8,
                    "ocrText",path,"hashTotal",100,"visualChecked",72))));
            check(true, "Foto · 11 entri diperiksa".equals(
                ScanNotificationPolicy.progressText("media",java.util.Map.of(
                    "mask",mask,"stage","image","item",path,"processed",11,"total",path))));
            check(true, "Pemeriksaan duplikat · 3 dari 7 diperiksa · 1 dilewati".equals(
                ScanNotificationPolicy.progressText("media",java.util.Map.of(
                    "mask", mask, "item", path, "stage", "duplicates", "hashChecked",3,
                    "hashTotal",7L, "hashSkipped",1, "processed",25))));
            check(true, "Folder dan dokumen lokal · 4 entri diperiksa · 2 dilewati".equals(
                ScanNotificationPolicy.progressText("documents",java.util.Map.of(
                    "mask",mask,"item",path,"source",path,"processed",4,"skipped",2))));
        }
        check(true,"Menyiapkan pemindaian".equals(ScanNotificationPolicy.progressText("media",
            java.util.Map.of("stage",path,"processed",path,"skipped",-1))));
        System.out.println("PASS: notification gate across API 30–36 and privacy-safe scan stages");
    }
}
