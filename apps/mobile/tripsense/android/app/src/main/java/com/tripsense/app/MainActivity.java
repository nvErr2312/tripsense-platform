package com.tripsense.app;

import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.os.Build;
import android.os.Bundle;

import io.flutter.embedding.android.FlutterActivity;

public class MainActivity extends FlutterActivity {
    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        createNotificationChannels();
    }

    // Ids match the channelId the backend puts on each push ("tripsense_" + category).
    private void createNotificationChannels() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return;
        NotificationManager manager = getSystemService(NotificationManager.class);
        if (manager == null) return;
        boolean vietnamese = "vi".equals(java.util.Locale.getDefault().getLanguage());
        String[][] channels = {
            {"tripsense_messages", vietnamese ? "Tin nhắn" : "Messages"},
            {"tripsense_community", vietnamese ? "Cộng đồng" : "Community"},
            {"tripsense_trips", vietnamese ? "Chuyến đi" : "Trips"},
            {"tripsense_bookings", vietnamese ? "Đặt chỗ" : "Bookings"},
        };
        for (String[] channel : channels) {
            manager.createNotificationChannel(new NotificationChannel(
                    channel[0], channel[1], NotificationManager.IMPORTANCE_HIGH));
        }
    }
}
