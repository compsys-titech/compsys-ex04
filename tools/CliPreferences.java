// RARS CLI only. Store settings under the two per-run roots. The GUI keeps its
// normal provider. The precompiled classes let students use a JRE without javac.
// To rebuild tools/macos/*.b64 from the repository root (Temurin JDK 21, macOS):
//   out=$(mktemp -d)
//   javac --release 8 -g:none -d "$out" tools/CliPreferences.java
//   for c in CliPreferences RunNode; do
//       base64 -b 76 -i "$out/$c.class" -o "tools/macos/$c.class.b64"
//   done
// Windows uses the same source with the separate payload in tools/run.ps1.
import java.io.File;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.nio.file.Files;
import java.util.Properties;
import java.util.prefs.AbstractPreferences;
import java.util.prefs.BackingStoreException;
import java.util.prefs.Preferences;
import java.util.prefs.PreferencesFactory;

public final class CliPreferences implements PreferencesFactory {
    private final Preferences user = new RunNode(null, "", new File(System.getProperty("java.util.prefs.userRoot")));
    private final Preferences system = new RunNode(null, "", new File(System.getProperty("java.util.prefs.systemRoot")));
    public Preferences userRoot() { return user; }
    public Preferences systemRoot() { return system; }
}

final class RunNode extends AbstractPreferences {
    private final File directory;
    private final Properties values = new Properties();

    RunNode(RunNode parent, String name, File directory) {
        super(parent, name);
        this.directory = directory;
        try {
            syncSpi();
        } catch (BackingStoreException error) {
            throw new IllegalStateException(error);
        }
    }

    protected void putSpi(String key, String value) { values.setProperty(key, value); }
    protected String getSpi(String key) { return values.getProperty(key); }
    protected void removeSpi(String key) { values.remove(key); }
    protected String[] keysSpi() { return values.stringPropertyNames().toArray(new String[0]); }
    protected String[] childrenNamesSpi() {
        File[] children = directory.listFiles(File::isDirectory);
        if (children == null) return new String[0];
        String[] names = new String[children.length];
        for (int i = 0; i < children.length; i++) names[i] = children[i].getName();
        return names;
    }

    protected AbstractPreferences childSpi(String name) {
        // RARS uses its Java package names for nodes.
        if (!name.matches("[A-Za-z0-9_-]+")) throw new IllegalArgumentException(name);
        return new RunNode(this, name, new File(directory, name));
    }

    protected void removeNodeSpi() throws BackingStoreException {
        try {
            Files.deleteIfExists(new File(directory, "values.properties").toPath());
            Files.deleteIfExists(directory.toPath());
        } catch (IOException error) { throw new BackingStoreException(error); }
    }

    protected void syncSpi() throws BackingStoreException {
        File file = new File(directory, "values.properties");
        if (!file.isFile()) return;
        try (InputStream input = Files.newInputStream(file.toPath())) {
            values.load(input);
        } catch (IOException error) { throw new BackingStoreException(error); }
    }

    protected void flushSpi() throws BackingStoreException {
        try {
            Files.createDirectories(directory.toPath());
            try (OutputStream out = Files.newOutputStream(new File(directory, "values.properties").toPath())) {
                values.store(out, null);
            }
        } catch (IOException error) { throw new BackingStoreException(error); }
    }
}
