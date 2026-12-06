# MediaPipe Face Landmarker float16/1 model notices

These model files are copied from Google's official `face_landmarker.task` bundle. Their source, byte counts, and SHA-256 values are recorded in `model_manifest.json`.

## Included models

- `face_detector.tflite` — BlazeFace short-range. Model card: <https://storage.googleapis.com/mediapipe-assets/MediaPipe%20BlazeFace%20Model%20Card%20%28Short%20Range%29.pdf>.
- `face_landmarks_detector.tflite` — MediaPipe Face Mesh V2. Model card: <https://storage.googleapis.com/mediapipe-assets/Model%20Card%20MediaPipe%20Face%20Mesh%20V2.pdf>.
- `face_blendshapes.tflite` — MediaPipe Blendshape V2. Model card: <https://storage.googleapis.com/mediapipe-assets/Model%20Card%20MediaPipe%20Blendshape%20V2.pdf>.

The cited model cards state Apache License 2.0. Authors listed by the cards are Valentin Bazarevsky and Artsiom Ablavatsky (BlazeFace); Geng Yan and Ivan Grishchenko (Face Mesh); and Ivan Grishchenko, Geng Yan, Andrei Zanfir, and Eduard Gabriel Bazavan (Blendshapes). The license text is included in `LICENSE-2.0.txt`.

The bundle also contains `geometry_pipeline_metadata_landmarks.binarypb`. It is deliberately not extracted here because its independent provenance and redistribution notice have not yet been verified.

The models are presently stored outside the Android assets directory and are not packaged into the APK. The app does not yet run these models; this directory is the pinned source for the offline inference prototype.
