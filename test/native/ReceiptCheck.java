import com.mycleaningmemories.my_cleaning_memories.ReceiptSignals;

class ReceiptCheck {
    static void check(String input, String state, int reasons) {
        var result = ReceiptSignals.INSTANCE.assess(input);
        if (!state.equals(result.getState()) || reasons != result.getReasons())
            throw new AssertionError(result);
    }
    public static void main(String[] args) {
        check("Tolong transfer besok ya", "clear", 32);
        check("Transfer berhasil\nRp 123.000\nNo. Referensi: X00000\n08:35 BCA", "likely", 63);
        check("Pembayaran sukses IDR 10,000", "likely", 35);
        check("Rp20.000", "uncertain", 1);
        check("Transfer berhasil", "uncertain", 34);
        check("R p", "uncertain", 0);
        check("", "uncertain", 0);
        check("Kita bertemu jam 12:00", "clear", 8);
        System.out.println("PASS: receipt reasons, masked examples, ordinary chat, incomplete and empty text");
    }
}
