import com.mycleaningmemories.my_cleaning_memories.PhotoHints;

class PhotoHintsCheck {
    static int checks;
    static void check(boolean condition) {
        checks++;
        if (!condition) throw new AssertionError("Failed check " + checks);
    }

    static PhotoHints photo(String name, String folder) {
        return PhotoHints.classify(name,folder,"image/png",1080L,2400L,0L,1710000000L);
    }

    public static void main(String[] args) {
        var sent = photo("send.png","Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Images/Sent/");
        check(sent.getSource().equals("whatsapp") && sent.getSourceHint().equals("folder"));
        check(sent.getShotHint()==null && !sent.getScreenShape());
        check(sent.getDateKind().equals("modified") && sent.getStamp()==1710000000000L);
        var old = photo("IMG-20250301-WA0042.jpg","WhatsApp/Media/WhatsApp Images/");
        check(old.getSourceHint().equals("both"));
        check(photo("WhatsApp Image 2024-03-02.jpeg",null).getSourceHint().equals("name"));
        check(photo("IMG-20250301-WA0042.jpg","Download/").getSource().equals("whatsapp"));
        check(photo("x.png","Android/media/com.whatsapp.w4b/WhatsApp Business/Media/WhatsApp Business Images/").getSource().equals("whatsapp"));
        var renamed = photo("other.png","DCIM/Screenshots/");
        check(renamed.getShotHint().equals("folder") && renamed.getScreenShape());
        check(photo("screen_Shot 2025.png",null).getShotHint().equals("name"));
        check(photo("Tangkapan Layar_20250301.png","Pictures/Tangkapan Layar/").getShotHint().equals("both"));
        var both = photo("Screenshot_20250301-103000.png","WhatsApp Images/");
        check(both.getSource().equals("whatsapp") && both.getShotHint().equals("name"));
        var camera = photo("IMG_20250101.png","DCIM/Camera/");
        check(camera.getSource().equals("camera") && camera.getShotHint()==null);
        check(photo("camera.png","Pictures/").getSource().equals("unknown"));
        check(photo("not-a-screenshot.jpg","MyScreenshots2/").getShotHint()==null);
        check(photo("IMG-123-WA.jpg","notwhatsapp/").getSource().equals("unknown"));
        var unknown = PhotoHints.classify(null,null,null,null,null,null,null);
        check(unknown.getSource().equals("unknown") && unknown.getDateKind().equals("unknown") && unknown.getStamp()==null);
        var taken = PhotoHints.classify("Screenshot.png",null,"image/png",null,null,1730000000000L,1750000000L);
        check(taken.getDateKind().equals("taken") && taken.getStamp()==1730000000000L);
        var invalid = PhotoHints.classify("Screenshot.png","WhatsApp/","video/mp4",1920L,1080L,-1L,Long.MAX_VALUE);
        check(invalid.getSource().equals("unknown") && invalid.getStamp()==null && invalid.getShotHint()==null);
        System.out.println(checks+" photo source, screenshot and date checks passed");
    }
}
