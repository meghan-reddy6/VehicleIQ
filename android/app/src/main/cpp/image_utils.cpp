#include <stdint.h>
#include <algorithm>
#include <cmath>

extern "C" {

__attribute__((visibility("default"))) __attribute__((used))
void preprocess_yuv_for_tflite(
    const uint8_t* yBytes, const uint8_t* uBytes, const uint8_t* vBytes,
    int width, int height,
    int yRowStride, int uvRowStride, int uvPixelStride,
    int targetWidth, int targetHeight,
    int isNCHW,
    float* outputBuffer) {

    int rotW = height;
    int rotH = width;

    double scale = (double)targetWidth / std::max(rotW, rotH);
    int newW = (int)std::round(rotW * scale);
    int newH = (int)std::round(rotH * scale);

    int offsetX = (targetWidth - newW) / 2;
    int offsetY = (targetHeight - newH) / 2;
    int planeSize = targetWidth * targetHeight;

    for (int ty = 0; ty < targetHeight; ty++) {
        int imgY = ty - offsetY;
        for (int tx = 0; tx < targetWidth; tx++) {
            int imgX = tx - offsetX;
            
            float r = 114.0f, g = 114.0f, b = 114.0f; // Grey padding

            if (imgX >= 0 && imgX < newW && imgY >= 0 && imgY < newH) {
                int rotX = std::max(0, std::min(rotW - 1, (int)std::floor(imgX / scale)));
                int rotY = std::max(0, std::min(rotH - 1, (int)std::floor(imgY / scale)));

                int origX = std::max(0, std::min(width - 1, rotY));
                int origY = std::max(0, std::min(height - 1, height - 1 - rotX));

                int pY = origY * yRowStride + origX;
                int uvX = origX / 2;
                int uvY = origY / 2;
                int pUV = uvY * uvRowStride + uvX * uvPixelStride;

                int y_val = yBytes[pY];
                int u_val = uBytes[pUV] - 128;
                int v_val = vBytes[pUV] - 128;

                int r_int = y_val + (int)(1.402f * v_val);
                int g_int = y_val - (int)(0.344f * u_val + 0.714f * v_val);
                int b_int = y_val + (int)(1.772f * u_val);

                r = (float)std::max(0, std::min(255, r_int));
                g = (float)std::max(0, std::min(255, g_int));
                b = (float)std::max(0, std::min(255, b_int));
            }

            if (isNCHW) {
                int idx = ty * targetWidth + tx;
                outputBuffer[idx] = r / 255.0f;
                outputBuffer[idx + planeSize] = g / 255.0f;
                outputBuffer[idx + 2 * planeSize] = b / 255.0f;
            } else {
                int outIdx = (ty * targetWidth + tx) * 3;
                outputBuffer[outIdx] = r / 255.0f;
                outputBuffer[outIdx + 1] = g / 255.0f;
                outputBuffer[outIdx + 2] = b / 255.0f;
            }
        }
    }
}

} // extern "C"
