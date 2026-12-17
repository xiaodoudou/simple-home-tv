package com.simplehometv;

import android.app.Activity;
import android.content.Context;
import android.content.Intent;
import android.media.tv.TvContract;
import android.media.tv.TvView;
import android.os.Bundle;
import android.widget.FrameLayout;

/** An input full screen, for TVs where no app takes the passthrough link (Xiaomi's China firmware). */
public class InputActivity extends Activity {

    private static final String EXTRA_INPUT = "input";
    private static final String EXTRA_WAKE = "wake";
    private static final long WAKE_RETRY_MS = 3000;

    private static InputActivity front;

    private TvView tv;
    private String inputId;
    private boolean video;
    private boolean onDevice;
    private int wakes;

    static boolean inFront() {
        return front != null;
    }

    /** A short Home over an input, from HomeButton: the device's own Home. */
    static void pressHome() {
        InputActivity a = front;
        if (a == null) return;
        long now = android.os.SystemClock.uptimeMillis();
        a.tv.dispatchKeyEvent(new android.view.KeyEvent(now, now, android.view.KeyEvent.ACTION_DOWN, android.view.KeyEvent.KEYCODE_HOME, 0));
        a.tv.dispatchKeyEvent(new android.view.KeyEvent(now, now, android.view.KeyEvent.ACTION_UP, android.view.KeyEvent.KEYCODE_HOME, 0));
    }

    static Intent intent(Context c, String inputId, boolean wake) {
        return new Intent(c, InputActivity.class).putExtra(EXTRA_INPUT, inputId).putExtra(EXTRA_WAKE, wake)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
    }

    /**
     * No picture on the port: tune its CEC device, which sends it Power On. The picture then goes back to the port,
     * since on Xiaomi the device's own input carries no sound.
     */
    private final Runnable rewake = new Runnable() {
        @Override public void run() {
            if (video || wakes-- <= 0) return;
            String device = Catalog.cecDevice(InputActivity.this, inputId);
            if (device != null) {
                android.util.Log.i("SimpleHome", "input: no picture, waking " + device);
                onDevice = true;
                tv.tune(device, TvContract.buildChannelUriForPassthroughInput(device));
            }
            tv.postDelayed(this, WAKE_RETRY_MS);
        }
    };

    private void tunePort() {
        onDevice = false;
        tv.tune(inputId, TvContract.buildChannelUriForPassthroughInput(inputId));
    }

    @Override protected void onCreate(Bundle b) {
        super.onCreate(b);
        inputId = getIntent().getStringExtra(EXTRA_INPUT);
        FrameLayout root = new FrameLayout(this);
        root.setBackgroundColor(0xFF000000);
        tv = new TvView(this);
        tv.setZOrderOnTop(true);        // under the window, these TVs never show the picture
        root.addView(tv, new FrameLayout.LayoutParams(-1, -1));
        setContentView(root);
        tv.setFocusable(true);
        tv.requestFocus();
        tv.setCallback(new TvView.TvInputCallback() {
            @Override public void onVideoAvailable(String id) {
                if (onDevice) {
                    tunePort();
                    return;
                }
                video = true;
            }

            @Override public void onVideoUnavailable(String id, int reason) {
                video = false;
            }
        });
    }

    /** The remote's keys go to the input, which passes them to the HDMI device over CEC. */
    @Override public boolean dispatchKeyEvent(android.view.KeyEvent e) {
        if (tv.dispatchKeyEvent(e)) return true;
        return super.dispatchKeyEvent(e);
    }

    @Override protected void onResume() {
        super.onResume();
        if (inputId == null) {
            finish();
            return;
        }
        video = false;
        tunePort();
        if (getIntent().getBooleanExtra(EXTRA_WAKE, false)) {
            wakes = 2;
            tv.postDelayed(rewake, WAKE_RETRY_MS);
        }
        front = this;
        HomeButton.filterKeys(true);
    }

    @Override protected void onPause() {
        super.onPause();
        tv.removeCallbacks(rewake);
        if (front == this) front = null;
        HomeButton.filterKeys(false);
    }

    @Override protected void onStop() {
        super.onStop();
        tv.reset();
        finish();       // the home opens the input again from its tile
    }
}
