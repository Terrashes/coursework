package ru.terrashes.currency_tracker;

import android.content.ActivityNotFoundException;
import android.content.Intent;

import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodChannel;

public class MainActivity extends FlutterActivity {
    @Override
    public void configureFlutterEngine(FlutterEngine engine) {
        super.configureFlutterEngine(engine);
        MethodChannel channel = new MethodChannel(
                engine.getDartExecutor().getBinaryMessenger(), "currency_tracker/share");
        channel.setMethodCallHandler((call, result) -> {
            if (!"shareText".equals(call.method)) {
                result.notImplemented();
                return;
            }
            if (!(call.arguments instanceof String) || ((String) call.arguments).trim().isEmpty()) {
                result.error("EMPTY_TEXT", "Missing conversion result", null);
                return;
            }
            Intent send = new Intent(Intent.ACTION_SEND)
                    .setType("text/plain")
                    .putExtra(Intent.EXTRA_TEXT, (String) call.arguments);
            try {
                startActivity(Intent.createChooser(send, null));
                result.success(null);
            } catch (ActivityNotFoundException e) {
                result.error("NO_CHOOSER", "Android Sharesheet is unavailable", null);
            }
        });
    }
}
