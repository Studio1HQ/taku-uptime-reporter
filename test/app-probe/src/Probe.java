package com.example.godmodeprobe;

import android.app.Activity;
import android.net.LocalSocket;
import android.net.LocalSocketAddress;
import android.os.Bundle;
import android.util.Log;
import java.io.*;

/** An ordinary app, with its own UID and no permissions, asking the God Mode host for its plugin list. */
public final class Probe extends Activity {
    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        new Thread(() -> {
            try (LocalSocket socket = new LocalSocket()) {
                socket.connect(new LocalSocketAddress("taku-godmode", LocalSocketAddress.Namespace.ABSTRACT));
                socket.getOutputStream().write("{\"operation\":\"list\"}\n".getBytes());
                Log.i("GodModeProbe", "uid=" + android.os.Process.myUid() + " reply=" + new BufferedReader(new InputStreamReader(socket.getInputStream())).readLine());
            } catch (Exception error) { Log.i("GodModeProbe", "uid=" + android.os.Process.myUid() + " error=" + error); }
        }).start();
    }
}
