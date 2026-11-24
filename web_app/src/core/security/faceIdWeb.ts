import * as faceapi from '@vladmandic/face-api';
import {
  computeEyeAspectRatio,
  descriptorDistance,
  formatAverageDescriptor128,
} from './faceGeometry';

export { computeEyeAspectRatio, descriptorDistance, formatAverageDescriptor128 };

let modelsPromise: Promise<void> | null = null;

export interface LiveFaceDetection {
  box: { x: number; y: number; width: number; height: number };
  landmarks: faceapi.Point[];
  nosePoint: faceapi.Point;
  ear: number;
  descriptor: Float32Array;
}

export type FrameScanResult =
  | { status: 'NO_FACE' }
  | { status: 'MULTIPLE_FACES'; count: number }
  | { status: 'TOO_FAR' }
  | { status: 'OK'; detection: LiveFaceDetection };

export async function loadFaceModels(): Promise<void> {
  if (!modelsPromise) {
    modelsPromise = Promise.all([
      faceapi.nets.tinyFaceDetector.loadFromUri('/models'),
      faceapi.nets.faceLandmark68TinyNet.loadFromUri('/models'),
      faceapi.nets.faceRecognitionNet.loadFromUri('/models'),
    ]).then(() => undefined);
  }
  return modelsPromise;
}

export async function detectLiveFaceFrame(video: HTMLVideoElement): Promise<FrameScanResult> {
  if (video.readyState < 2 || video.videoWidth === 0 || video.videoHeight === 0) {
    return { status: 'NO_FACE' };
  }

  const options = new faceapi.TinyFaceDetectorOptions({
    inputSize: 320,
    scoreThreshold: 0.62,
  });

  const detections = await faceapi
    .detectAllFaces(video, options)
    .withFaceLandmarks(true)
    .withFaceDescriptors();

  if (detections.length === 0) {
    return { status: 'NO_FACE' };
  }
  if (detections.length > 1) {
    return { status: 'MULTIPLE_FACES', count: detections.length };
  }

  const single = detections[0];
  const { x, y, width, height } = single.detection.box;
  if (width < 85 || height < 85) {
    return { status: 'TOO_FAR' };
  }

  const leftEar = computeEyeAspectRatio(single.landmarks.getLeftEye());
  const rightEar = computeEyeAspectRatio(single.landmarks.getRightEye());
  const ear = (leftEar + rightEar) / 2.0;
  const nosePts = single.landmarks.getNose();
  const nosePoint = nosePts[3] || nosePts[0];

  return {
    status: 'OK',
    detection: {
      box: { x, y, width, height },
      landmarks: single.landmarks.positions,
      nosePoint,
      ear,
      descriptor: single.descriptor,
    },
  };
}
