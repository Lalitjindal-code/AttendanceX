import java.io.*;
import java.nio.*;
import java.util.*;
import java.util.jar.*;
import java.util.zip.*;
import java.security.cert.X509Certificate;

// Run in source-file mode with Java 17+. APK signatures are checked separately by apksigner.
class VerifyRelease {
  public static void main(String[] args) throws Exception {
    if (args.length != 3) throw new IllegalArgumentException("Expected AAB and APK paths and APK signer SHA-256");
    try (JarFile bundle = new JarFile(args[0], true); ZipFile apk = new ZipFile(args[1])) {
      X509Certificate signer = null;
      var entries = bundle.entries();
      while (entries.hasMoreElements()) {
        var entry = entries.nextElement();
        if (entry.isDirectory() || entry.getName().startsWith("META-INF/")) continue;
        try (var stream = bundle.getInputStream(entry)) {
          stream.transferTo(OutputStream.nullOutputStream());
        }
        var certs = entry.getCertificates();
        if (certs == null || certs.length == 0) throw new IOException("Unsigned bundle entry: " + entry);
        var cert = (X509Certificate)certs[0];
        if (signer != null && !signer.equals(cert)) throw new IOException("Inconsistent AAB signer");
        signer = cert;
      }
      if (signer == null || signer.getSubjectX500Principal().getName().contains("CN=Android Debug"))
        throw new IOException("AAB needs a release signer");
      signer.checkValidity();
      String fingerprint = HexFormat.of().formatHex(
          java.security.MessageDigest.getInstance("SHA-256").digest(signer.getEncoded()));
      String expected = normalizeFingerprint(args[2]);
      if (!fingerprint.equals(expected))
        throw new IOException("APK and AAB signers differ (APK " + expected + ", AAB " + fingerprint + ")");
      verifyNative(bundle, "base/lib/");
      verifyNative(apk, "lib/");
      System.out.println("AAB signature and 64-bit ELF alignment checks passed");
    }
  }

  static String normalizeFingerprint(String value) {
    String normalized = value.replaceAll("[:\\s-]", "").toLowerCase(Locale.ROOT);
    if (!normalized.matches("[0-9a-f]{64}"))
      throw new IllegalArgumentException("Expected a 64-digit APK signer SHA-256 fingerprint");
    return normalized;
  }

  static void verifyNative(ZipFile zip, String prefix) throws IOException {
    for (String abi : List.of("arm64-v8a", "x86_64")) {
      String dir = prefix + abi + "/";
      if (zip.getEntry(dir + "libapp.so") == null || zip.getEntry(dir + "libisar.so") == null)
        throw new IOException("Missing app or database library in " + dir);
      for (var entry : Collections.list(zip.entries())) {
        if (!entry.getName().startsWith(dir) || !entry.getName().endsWith(".so")) continue;
        try (var stream = zip.getInputStream(entry)) {
          var data = ByteBuffer.wrap(stream.readAllBytes()).order(ByteOrder.LITTLE_ENDIAN);
          if (data.getInt(0) != 0x464c457f || data.get(4) != 2 || data.get(5) != 1)
            throw new IOException("Unexpected ELF format: " + entry);
          int offset = Math.toIntExact(data.getLong(32));
          int stride = Short.toUnsignedInt(data.getShort(54));
          int count = Short.toUnsignedInt(data.getShort(56));
          int loads = 0;
          for (int i = 0; i < count; i++, offset += stride) {
            if (data.getInt(offset) != 1) continue;
            loads++;
            if (data.getLong(offset+48) < 16384 ||
                (data.getLong(offset+8) - data.getLong(offset+16)) % 16384 != 0)
              throw new IOException("16 KB alignment failed: " + entry);
          }
          if (loads == 0) throw new IOException("Missing ELF load segments: " + entry);
        }
      }
    }
  }
}
