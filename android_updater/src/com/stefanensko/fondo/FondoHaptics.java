package com.stefanensko.fondo;

import android.app.Activity;
import android.content.Context;
import android.os.Build;
import android.os.VibrationEffect;
import android.os.Vibrator;
import android.os.VibratorManager;

/**
 * Rich Android VibrationEffect wrapper callable from GDScript via JavaClassWrapper.
 */
public final class FondoHaptics {
    private FondoHaptics() {}

    private static Vibrator getVibrator(Activity activity) {
        if (activity == null) return null;
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            VibratorManager vm = (VibratorManager) activity.getSystemService(Context.VIBRATOR_MANAGER_SERVICE);
            return vm != null ? vm.getDefaultVibrator() : null;
        }
        return (Vibrator) activity.getSystemService(Context.VIBRATOR_SERVICE);
    }

    public static void pulse(Activity activity, int durationMs, int amplitude) {
        Vibrator v = getVibrator(activity);
        if (v == null || !v.hasVibrator()) return;
        int dur = Math.max(5, Math.min(durationMs, 300));
        int amp = Math.max(1, Math.min(amplitude, 255));
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            v.vibrate(VibrationEffect.createOneShot(dur, amp));
        } else {
            v.vibrate(dur);
        }
    }

    public static void doubleTap(Activity activity) {
        Vibrator v = getVibrator(activity);
        if (v == null || !v.hasVibrator()) return;
        long[] timings = new long[] { 0, 18, 32, 26 };
        int[] amps = new int[] { 0, 110, 0, 180 };
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            v.vibrate(VibrationEffect.createWaveform(timings, amps, -1));
        } else {
            v.vibrate(timings, -1);
        }
    }
}
