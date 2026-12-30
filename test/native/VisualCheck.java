import com.mycleaningmemories.my_cleaning_memories.VisualHash;
import com.mycleaningmemories.my_cleaning_memories.VisualIndex;
import com.mycleaningmemories.my_cleaning_memories.VisualMatch;
import java.awt.*;
import java.awt.image.BufferedImage;
import java.io.*;
import java.util.ArrayList;
import java.util.Random;
import javax.imageio.*;

class VisualCheck {
    static void check(boolean ok) { if (!ok) throw new AssertionError(); }

    static BufferedImage fixture(boolean smile) {
        var image = new BufferedImage(360,320,BufferedImage.TYPE_INT_RGB);
        Graphics2D g = image.createGraphics();
        g.setPaint(new GradientPaint(0,0,Color.GRAY,320,320,Color.DARK_GRAY));
        g.fillRect(0,0,360,320);
        g.setColor(Color.ORANGE);
        g.fillOval(56,35,248,250);
        g.setColor(Color.BLACK);
        g.fillOval(116,105,30,33);
        g.fillOval(214,105,30,33);
        g.setStroke(new BasicStroke(12));
        g.drawArc(120,smile?158:206,120,70,0,smile?-180:180);
        g.dispose();
        return image;
    }

    static BufferedImage jpeg(BufferedImage image, float quality) throws Exception {
        var writer = ImageIO.getImageWritersByFormatName("jpeg").next();
        var params = writer.getDefaultWriteParam();
        params.setCompressionMode(ImageWriteParam.MODE_EXPLICIT);
        params.setCompressionQuality(quality);
        var out = new ByteArrayOutputStream();
        try (var stream = ImageIO.createImageOutputStream(out)) {
            writer.setOutput(stream);
            writer.write(null,new IIOImage(image,null,null),params);
        } finally { writer.dispose(); }
        return ImageIO.read(new ByteArrayInputStream(out.toByteArray()));
    }

    static long hash(BufferedImage image) {
        var sample = new BufferedImage(72,64,BufferedImage.TYPE_INT_RGB);
        Graphics2D g = sample.createGraphics();
        g.setRenderingHint(RenderingHints.KEY_INTERPOLATION,RenderingHints.VALUE_INTERPOLATION_BILINEAR);
        g.drawImage(image,0,0,72,64,null);
        g.dispose();
        return VisualHash.fromPixels(sample.getRGB(0,0,72,64,null,0,72)).getBits();
    }

    public static void main(String[] args) throws Exception {
        var original = fixture(true);
        long base = hash(jpeg(original,.95f));
        int recompressed = Long.bitCount(base ^ hash(jpeg(original,.48f)));
        int expression = Long.bitCount(base ^ hash(fixture(false)));
        int crop = Long.bitCount(base ^ hash(original.getSubimage(72,52,230,216)));
        System.out.printf("JPEG=%d, expression=%d, crop=%d%n",recompressed,expression,crop);
        check(recompressed<=10);
        check(VisualHash.fromPixels(new int[72*64]) == null);
        int[] stripes = new int[72*64], grid = new int[72*64];
        for (int i=0;i<stripes.length;i++) {
            int value = (i%72/8)%2==0 ? 120 : 10;
            stripes[i] = 0xff000000 | (value * 0x010101);
            grid[i] = 0xff000000 | ((value + ((i/72/8)%2)*130) * 0x010101);
        }
        check(VisualHash.fromPixels(stripes).getBits()==VisualHash.fromPixels(grid).getBits());
        System.out.println("Known false positive: stripes and grid share a horizontal dHash");
        var chain = new VisualIndex(3);
        check(chain.matchOrAdd(1,0L)==null);
        check(chain.matchOrAdd(2,1023L).getDistance()==10);
        check(chain.matchOrAdd(3,1048575L)==null);
        long spread = (7L<<48) | (7L<<32) | (3L<<16) | 3L;
        var boundary = new VisualIndex(3);
        check(boundary.matchOrAdd(1,Long.MIN_VALUE)==null);
        check(boundary.matchOrAdd(2,Long.MIN_VALUE^spread).getDistance()==10);
        check(boundary.matchOrAdd(3,Long.MIN_VALUE^spread^4L)==null);

        var random = new Random(42);
        var index = new VisualIndex(2000);
        var refs = new ArrayList<Long>();
        for(int i=0;i<2000;i++) {
            long bits=random.nextLong();
            if(i%2==1) {
                bits=refs.get(random.nextInt(refs.size()));
                for(int n=0;n<i%16;n++) bits^=1L<<random.nextInt(64);
            }
            int best=11;
            for(long ref:refs) best=Math.min(best,Long.bitCount(bits^ref));
            VisualMatch match=index.matchOrAdd(refs.size(),bits);
            if(best==11) {check(match==null);refs.add(bits);}
            else check(match!=null && match.getDistance()==best &&
                Long.bitCount(bits^refs.get((int)match.getReference()))==best);
        }
        var large = new VisualIndex(50000);
        long start=System.nanoTime();
        for(int n=0;n<50000;n++) large.matchOrAdd(n,random.nextLong());
        System.out.println("PASS chain, boundary, dark, exhaustive 2000, 50000 random hashes in "+
            (System.nanoTime()-start)/1000000+" ms (host JVM)");
    }
}
