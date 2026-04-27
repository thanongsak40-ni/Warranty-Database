import { BrowserRouter, Routes, Route, Navigate } from 'react-router-dom'
import Layout from './components/Layout'
import Warranty from './pages/Warranty'
import UnitDetail from './pages/UnitDetail'
import CommonAreaWarranty from './pages/CommonAreaWarranty'
import Settings from './pages/Settings'
import AuditLog from './pages/AuditLog'
import Login from './pages/Login'
import { useAuth } from './contexts/AuthContext'

function ProtectedRoutes() {
  const { user, loading } = useAuth()
  if (loading) return (
    <div className="min-h-screen flex items-center justify-center bg-slate-50">
      <div className="w-7 h-7 border-2 border-blue-500 border-t-transparent rounded-full animate-spin" />
    </div>
  )
  if (!user) return <Login />
  return (
    <Routes>
      <Route path="/" element={<Layout />}>
        <Route index element={<Navigate to="/warranty" replace />} />
        <Route path="warranty" element={<Warranty />} />
        <Route path="warranty/unit/:unitId" element={<UnitDetail />} />
        <Route path="common-area" element={<CommonAreaWarranty />} />
        <Route path="settings" element={<Settings />} />
        <Route path="audit-log" element={<AuditLog />} />
      </Route>
    </Routes>
  )
}

export default function App() {
  return (
    <BrowserRouter>
      <ProtectedRoutes />
    </BrowserRouter>
  )
}
