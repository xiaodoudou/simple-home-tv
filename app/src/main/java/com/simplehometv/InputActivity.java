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

    private static InputActivity front;

    private TvView tv;
    private String inputId;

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

    static Intent intent(Context c, String inputId) {
        return new Intent(c, InputActivity.class).putExtra(EXTRA_INPUT, inputId).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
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
        tv.tune(inputId, TvContract.buildChannelUriForPassthroughInput(inputId));
        front = this;
        HomeButton.filterKeys(true);
    }

    @Override protected void onPause() {
        super.onPause();
        if (front == this) front = null;
        HomeButton.filterKeys(false);
    }

    @Override protected void onStop() {
        super.onStop();
        tv.reset();
        finish();       // the home opens the input again from its tile
    }
}
