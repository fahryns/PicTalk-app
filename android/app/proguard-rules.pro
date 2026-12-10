# PicTalk R8 rules for release builds.

# WorkManager persists jobs in a Room database and instantiates the generated
# implementation reflectively. R8 full mode can strip the no-arg constructor,
# crashing release startup with:
#   NoSuchMethodException: androidx.work.impl.WorkDatabase_Impl.<init>
-keep class androidx.work.impl.WorkDatabase_Impl { *; }
-keep class * extends androidx.room.RoomDatabase { <init>(); }

# WorkManager creates worker instances by reflection.
-keep class * extends androidx.work.ListenableWorker {
    <init>(...);
}

# Keep the app's own workers' names and constructors stable for scheduled jobs.
-keep class com.pictalk.pictalk.widget.WidgetSyncWorker { *; }
-keep class com.pictalk.pictalk.widget.WidgetReactWorker { *; }
