export const ENV = {
  apiBaseUrl: import.meta.env.VITE_API_BASE_URL || 'http://localhost:8081',
  aesKeyBase64:
    import.meta.env.VITE_AES_KEY_B64 || 'HPo7OLqB4Fkk4E2yGOtwqw8H5fHR9kNx67OR4g4UdlA=',
  aesIvBase64: import.meta.env.VITE_AES_IV_B64 || 'p5ldmBPdd/9pjC0bDC/nSg==',
  environment: import.meta.env.MODE || 'development',
};
