export interface Point2D {
  x: number;
  y: number;
}

function dist(a: Point2D, b: Point2D): number {
  return Math.hypot(a.x - b.x, a.y - b.y);
}

export function computeEyeAspectRatio(eye: Point2D[]): number {
  if (eye.length < 6) return 0.3;
  const v1 = dist(eye[1], eye[5]);
  const v2 = dist(eye[2], eye[4]);
  const h = dist(eye[0], eye[3]);
  return h > 0 ? (v1 + v2) / (2.0 * h) : 0.3;
}

export function descriptorDistance(a: ArrayLike<number>, b: ArrayLike<number>): number {
  let sum = 0;
  for (let i = 0; i < a.length; i++) {
    const diff = a[i] - b[i];
    sum += diff * diff;
  }
  return Math.sqrt(sum);
}

export function formatAverageDescriptor128(samples: Float32Array[]): string {
  if (samples.length === 0) {
    throw new Error('Se requieren muestras faciales válidas.');
  }
  const dims = samples[0].length;
  const avg = new Array<number>(dims).fill(0);
  for (const sample of samples) {
    for (let i = 0; i < dims; i++) {
      avg[i] += sample[i];
    }
  }
  for (let i = 0; i < dims; i++) {
    avg[i] /= samples.length;
  }
  return `VEC128:${avg.map((v) => v.toFixed(6)).join(',')}`;
}
