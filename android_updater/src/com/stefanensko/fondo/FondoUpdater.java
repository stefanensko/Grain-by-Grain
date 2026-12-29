package com.stefanensko.fondo;

import android.app.Activity;
import android.content.Intent;
import android.net.Uri;
import android.os.Build;
import android.provider.Settings;
import java.io.File;

/**
 * Helper invoked from GDScript via JavaClassWrapper to trigger in-app APK installation.
 */
public final class FondoUpdater {
    private FondoUpdater() {}

    public static boolean canInstall(Activity activity) {
        if (activity == null) {
            return false;
        }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return true;
        }
        return activity.getPackageManager().canRequestPackageInstalls();
    }

    public static void openInstallPermissionSettings(Activity activity) {
        if (activity == null || Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return;
        }
        Intent intent = new Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:" + activity.getPackageName())
        );
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        activity.startActivity(intent);
    }

    public static boolean installApk(Activity activity, String apkPath) {
        if (activity == null || apkPath == null || apkPath.isEmpty()) {
            return false;
        }
        File file = new File(apkPath);
        if (!file.exists() || !file.isFile()) {
            return false;
        }
        Uri contentUri = Uri.parse(
                "content://" + activity.getPackageName() + ".apkprovider/" + Uri.encode(file.getName())
        );
        Intent intent = new Intent(Intent.ACTION_VIEW);
        intent.setDataAndType(contentUri, "application/vnd.android.package-archive");
        intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION | Intent.FLAG_ACTIVITY_NEW_TASK);
        activity.startActivity(intent);
        return true;
    }
}
