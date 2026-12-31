import com.mycleaningmemories.my_cleaning_memories.DocumentPolicy;
import java.io.ByteArrayInputStream;
import java.nio.charset.StandardCharsets;
import java.util.Map;

class DocumentPolicyCheck {
    static final DocumentPolicy policy = DocumentPolicy.INSTANCE;
    static void check(boolean value) {
        if (!value) throw new AssertionError();
    }
    public static void main(String[] args) {
        check(policy.provider("com.android.externalstorage.documents","com.android.externalstorage",true));
        check(!policy.provider("cloud","com.android.externalstorage",true));
        check(!policy.provider("com.android.externalstorage.documents","other",true));
        check(!policy.provider("com.android.externalstorage.documents","com.android.externalstorage",false));
        for (String path : new String[]{"","Download","ANDROID","Android/dAta/private","android/obb",
                "folder/../Download","folder//doc","folder\\doc","/docs","a:b","folder/\u202Eexe"})
            check(!policy.allowed("primary:"+path,true));
        check(policy.allowed("primary:Download/Sub",true));
        check(policy.allowed("primary:Download/a.pdf",false));
        check(policy.child("primary:Test","primary:Test/a.pdf"));
        check(!policy.child("primary:Test","primary:Testing/a.pdf"));
        check(!policy.child("primary:Test","other:Test/a.pdf"));
        check(!policy.child("primary:Test","primary:Test/a/b"));
        check("office".equals(policy.kind("test.DoCx",null)));
        check("pdf".equals(policy.kind(null,"application/pdf")));
        check("apk".equals(policy.kind("test.apk","application/octet-stream")));
        check("archive".equals(policy.kind("test.7z",null)));
        check(policy.kind("test.apk","text/plain")==null);
        check(policy.kind("test.txt","application/vnd.android.package-archive")==null);
        check(policy.kind("test.jpg","image/jpeg")==null);
        check(policy.sensitive("ujian_akhir.pdf") && policy.sensitive("KTP.pdf"));
        check(!policy.sensitive("resep.txt"));
        var longText = "a".repeat(4095)+"€";
        var preview = policy.preview(new ByteArrayInputStream(longText.getBytes(StandardCharsets.UTF_8)));
        check(preview.getFirst().length()==4095 && preview.getSecond());
        check(policy.preview(new ByteArrayInputStream(new byte[]{1,0,2}))==null);
        check(policy.preview(new ByteArrayInputStream(new byte[]{(byte)0xff}))==null);
        check(policy.allowsRequest("pick",Map.of("tree",true)));
        check(policy.allowsRequest("page",Map.of("kind","text","age","all","size","all",
            "sort","size","since",1L,"offset",0,"session","s")));
        check(policy.allowsRequest("batch",Map.of("session","s")));
        check(policy.allowsRequest("scanStatus",Map.of()));
        check(!policy.allowsRequest("scanStatus",Map.of("uri","content://other")));
        check(policy.allowsRequest("pauseScan",Map.of("session","s")));
        check(!policy.allowsRequest("pauseScan",Map.of("session","")));
        check(!policy.allowsRequest("cancelScan",Map.of("session"," ")));
        check(policy.allowsRequest("cancelScan",Map.of("session","s")));
        check(!policy.allowsRequest("cancelScan",Map.of("session","s","documentKey",1)));
        check(policy.allowsRequest("forget",Map.of("session","s")));
        check(policy.allowsRequest("preview",Map.of("session","s","documentKey",1)));
        check(!policy.allowsRequest("preview",Map.of("session","s","id",1)));
        check(!policy.allowsRequest("preview",Map.of("session","s","documentKey",1,"action","select")));
        check(!policy.allowsRequest("pick",Map.of("tree",true,"uri","content://unknown")));
        check(!policy.allowsRequest("forget",Map.of("session","s","documentKey",1)));
        for (String method : new String[]{"delete","trash","setDecision","prepareCleanup","confirmTrash"})
            check(!policy.allowsRequest(method,Map.of("session","s","documentKey",1)));
        check(policy.canCleanMedia(0L,"test.jpg","image/jpeg"));
        check(policy.canCleanMedia(1L,"test.mp4","video/mp4"));
        check(!policy.canCleanMedia(1L,"test.jpg","image/jpeg"));
        check(!policy.canCleanMedia(0L,"test.mp4","video/mp4"));
        check(!policy.canCleanMedia(2L,"test.jpg","image/jpeg"));
        for (String mime : new String[]{null,"","image/","image/*","application/pdf","text/plain","application/octet-stream"})
            check(!policy.canCleanMedia(0L,"test.jpg",mime));
        for (String ext : new String[]{"PDF","txt","DoCX","XLSX","ppt","zip","7z","apk"}) {
            check(!policy.canCleanMedia(0L,"test."+ext,"image/jpeg"));
            check(!policy.canCleanMedia(1L,"test."+ext,"video/mp4"));
        }
        System.out.println("PASS: SAF provider, scope, read-only commands, bounded cancel, UTF-8 and media eligibility");
    }
}
