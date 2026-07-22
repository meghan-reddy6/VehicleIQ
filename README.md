# VehicleIQ

VehicleIQ is an AI-based vehicle owner recognition and vehicle verification app, utilizing on-device Machine Learning for fast, offline license plate detection and optical character recognition (OCR).

## Core Technologies
- **Flutter & Dart**: Cross-platform UI and state management using Riverpod.
- **TensorFlow Lite**: On-device YOLOv8 AI object detection running natively on the device's CPU/GPU via `tflite_flutter`.
- **Google ML Kit**: High-accuracy on-device OCR engine for text extraction from bounding boxes.
- **SQLite**: Local relational database for offline storage of registered vehicles and scan history logs.

## Setup Instructions

### 1. Requirements
- Flutter SDK (latest stable)
- Android Studio / Android SDK (Min SDK 24 for ML Kit)
- A physical Android device is recommended for testing the camera and AI models. 

### 2. Assets & Models
Ensure the following files are present in the `assets/models/` directory before building:
- `plate_detector.tflite` - The trained YOLOv8 model for license plate detection.
- `model_config.json` - Inference thresholds and tensor dimensions.

### 3. Run the Application
Connect an Android device in Developer Mode and run:
```bash
flutter run --release
```
*Note: Always run the app in `--release` or `--profile` mode when testing inference speeds. Debug mode runs Dart isolates via JIT compilation and severely bottlenecks the YUV image processing pipeline.*

## Key Features
- **Real-Time Video AI**: Processes live YUV420 camera frames instantly using a custom O(1) mathematical memory mapper (`FastYUV`).
- **Offline OCR Engine**: Converts bounding box tensors to Grayscale RGB byte streams and feeds them into ML Kit without saving temporary files to disk, enforcing strict regex for Indian license plates (including BH and TG series).
- **Manual Override Search**: A fallback manual search window with auto-suggestions.
- **Local Database & Offline Scanning**: Vehicles can be stored locally via the Add/Edit screens and scan logs are permanently saved for review.
- **CSV Export**: Complete scan logs can be exported and saved to the device's external storage.
