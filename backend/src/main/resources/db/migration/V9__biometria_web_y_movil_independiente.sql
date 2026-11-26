-- MIGRACIÓN V9: Separar plantillas biométricas Web (Face ID 128-D) y Móvil (Huella / Face ID hardware)
ALTER TABLE usuarios ADD COLUMN IF NOT EXISTS mobile_biometric_template TEXT;

UPDATE usuarios
SET mobile_biometric_template = face_id_template,
    face_id_template = NULL
WHERE face_id_template IS NOT NULL
  AND face_id_template NOT LIKE 'ENC_VEC128:%';
