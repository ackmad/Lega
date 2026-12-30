import static com.mycleaningmemories.my_cleaning_memories.CleanupStoreKt.*;
import com.mycleaningmemories.my_cleaning_memories.StreamDigest;
import java.io.ByteArrayInputStream;
import java.util.concurrent.atomic.AtomicInteger;

class CleanupCheck {
    static void check(boolean condition) {
        if (!condition) throw new AssertionError();
    }

    public static void main(String[] args) {
        byte[] data = new byte[131073];
        String expected = StreamDigest.compute(new ByteArrayInputStream(data),data.length,()->true);
        check(verifyContent(new ByteArrayInputStream(data),data.length,expected,()->true));
        AtomicInteger chunks = new AtomicInteger();
        check(!verifyContent(new ByteArrayInputStream(data),data.length,expected,
                ()->chunks.incrementAndGet()<3));
        data[data.length - 1] = 1;
        check(!verifyContent(new ByteArrayInputStream(data),data.length,expected,()->true));
        check(!verifyContent(new ByteArrayInputStream(data,0,128),data.length,expected,()->true));
        check(validGroup(3,3,1));
        check(validGroup(3,3,2));
        check(!validGroup(3,3,0));
        check(!validGroup(3,2,1));
        check(!validGroup(3,3,3));
        System.out.println("9 cleanup checks passed");
    }
}
