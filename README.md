# VehicleIQ

AI-based vehicle owner recognition and vehicle verification prototype.

## Setup Instructions

Because this project was scaffolded without the Flutter CLI directly generating the platform folders (due to environment constraints), please follow these steps to initialize the Android build environment.

### 1. Initialize Platform Folders
Run the following command in the root of the project to generate the `android/` and `ios/` folders:
```bash
flutter create --platforms=android .
```

### 2. Configure Android Permissions
To allow the camera and storage exports to work, you must add permissions to the generated `android/app/src/main/AndroidManifest.xml` file.

Open `android/app/src/main/AndroidManifest.xml` and add these lines inside the `<manifest>` tag, right before the `<application>` tag:

```xml
    <uses-permission android:name="android.permission.CAMERA" />
    <uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" android:maxSdkVersion="32" />
    <uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" android:maxSdkVersion="32" />
    
    <!-- For Android 13+ -->
    <uses-permission android:name="android.permission.READ_MEDIA_IMAGES" />
    <uses-permission android:name="android.permission.READ_MEDIA_VIDEO" />
```

### 3. Run the Application
Connect an Android device or start an emulator, then run:
```bash
flutter run
```

## Features Implemented
- **Riverpod Architecture**: Fully separated UI, State, Services, and Repositories.
- **SQLite Database**: Unique vehicle numbers, offline scan logs.
- **Live Camera Scanner**: Live stream processing without button capturing.
- **Mock AI Layer**: Detects number plates and extracts text with simulated delay.
- **CSV Export**: Export scan logs to device storage.
