import React from 'react';
import { Navigate } from 'react-router-dom';
import { sessionStorageUtil } from '../core/api/apiClient';

interface Props {
  children: React.ReactElement;
}

export const ProtectedRoute: React.FC<Props> = ({ children }) => {
  const token = sessionStorageUtil.getToken();
  if (!token) {
    return <Navigate to="/login" replace state={{ notice: 'Acceso bloqueado: inicia sesión para entrar a rutas protegidas.' }} />;
  }
  return children;
};
