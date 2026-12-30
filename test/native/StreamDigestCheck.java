import com.mycleaningmemories.my_cleaning_memories.StreamDigest;
import java.awt.image.BufferedImage;
import java.io.*;
import java.nio.file.*;
import javax.imageio.ImageIO;

class StreamDigestCheck {
    static String hash(InputStream input, long length) {
        return StreamDigest.compute(input, length, () -> true);
    }

    static void check(boolean ok) {
        if (!ok) throw new AssertionError();
    }

    public static void main(String[] args) throws Exception {
        Path folder = Files.createTempDirectory("t06");
        Path a = folder.resolve("a.jpg"), b = folder.resolve("b.jpg");
        try {
            BufferedImage image = new BufferedImage(80, 80, BufferedImage.TYPE_INT_RGB);
            for (int y = 0; y < 80; y++)
                for (int x = 0; x < 80; x++)
                    image.setRGB(x, y, (x * 13177) ^ (y * 917));
            check(ImageIO.write(image, "jpeg", a.toFile()));
            Files.copy(a, b);
            String first = hash(Files.newInputStream(a), Files.size(a));
            check(first != null && first.length() == 64);
            check(first.equals(hash(Files.newInputStream(b), Files.size(b))));
            check(ImageIO.write(ImageIO.read(a.toFile()), "jpeg", b.toFile()));
            String recompressed = hash(Files.newInputStream(b), Files.size(b));
            check(recompressed != null && !first.equals(recompressed));
            byte[] bytes = new byte[180000];
            String original = hash(new ByteArrayInputStream(bytes), bytes.length);
            bytes[bytes.length-1] = 7;
            check(!original.equals(hash(new ByteArrayInputStream(bytes), bytes.length)));
            check(hash(new ByteArrayInputStream(bytes), bytes.length + 1) == null);
            check(hash(new ByteArrayInputStream(bytes), bytes.length - 1) == null);
            check(hash(new ByteArrayInputStream(bytes), 0) == null);
            final boolean[] closed = {false};
            InputStream broken = new FilterInputStream(new ByteArrayInputStream(bytes)) {
                int reads;
                public int read(byte[] b, int off, int len) throws IOException {
                    if (++reads > 1) throw new IOException();
                    return super.read(b, off, Math.min(64, len));
                }
                public void close() throws IOException { closed[0] = true; super.close(); }
            };
            check(hash(broken, bytes.length) == null && closed[0]);
            check(StreamDigest.compute(new ByteArrayInputStream(bytes), bytes.length, () -> false) == null);
            check("ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad".equals(
                hash(new ByteArrayInputStream(new byte[]{97,98,99}), 3)));
            System.out.println("PASS SHA-256: copies, JPEG recompression, same length, short/long, zero, IO failure, close, interruption, known vector");
        } finally {
            Files.deleteIfExists(b);
            Files.deleteIfExists(a);
            Files.deleteIfExists(folder);
        }
    }
}
