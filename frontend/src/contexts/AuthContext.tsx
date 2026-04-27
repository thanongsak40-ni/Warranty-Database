import { createContext, useContext, useState, useEffect, useCallback } from 'react'
import { supabase } from '../lib/supabase'

// ── Types ─────────────────────────────────────────────────────
export interface AppUser {
  id: string
  username: string
  display_name: string
  role: 'admin' | 'manager' | 'viewer'
  is_active: boolean
}

interface AuthContextValue {
  user: AppUser | null
  loading: boolean
  login: (username: string, password: string) => Promise<string | null>
  logout: () => void
}

const AuthContext = createContext<AuthContextValue>({
  user: null,
  loading: true,
  login: async () => 'Not initialized',
  logout: () => {},
})

// ── Helpers ───────────────────────────────────────────────────
async function sha256hex(text: string): Promise<string> {
  const buf = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text))
  return Array.from(new Uint8Array(buf)).map(b => b.toString(16).padStart(2, '0')).join('')
}

const STORAGE_KEY = 'sena_warranty_user'

// ── Provider ──────────────────────────────────────────────────
export function AuthProvider({ children }: { children: React.ReactNode }) {
  const [user, setUser] = useState<AppUser | null>(null)
  const [loading, setLoading] = useState(true)

  // Restore from localStorage on mount
  useEffect(() => {
    try {
      const stored = localStorage.getItem(STORAGE_KEY)
      if (stored) setUser(JSON.parse(stored) as AppUser)
    } catch { /* ignore */ }
    setLoading(false)
  }, [])

  const login = useCallback(async (username: string, password: string): Promise<string | null> => {
    try {
      const hash = await sha256hex(password)
      const { data, error } = await supabase
        .from('app_users')
        .select('id, username, display_name, role, is_active, password_hash')
        .eq('username', username.toLowerCase().trim())
        .eq('is_active', true)
        .single()

      if (error || !data) return 'ไม่พบชื่อผู้ใช้ หรือบัญชีถูกปิดการใช้งาน'
      if ((data as Record<string, unknown>).password_hash !== hash) return 'รหัสผ่านไม่ถูกต้อง'

      const appUser: AppUser = {
        id:           data.id,
        username:     data.username,
        display_name: data.display_name,
        role:         data.role as AppUser['role'],
        is_active:    data.is_active,
      }
      setUser(appUser)
      localStorage.setItem(STORAGE_KEY, JSON.stringify(appUser))

      // Update last_login (fire & forget)
      supabase.from('app_users').update({ last_login: new Date().toISOString() }).eq('id', appUser.id).then(() => {})

      return null // success
    } catch (e) {
      return e instanceof Error ? e.message : 'เกิดข้อผิดพลาด'
    }
  }, [])

  const logout = useCallback(() => {
    setUser(null)
    localStorage.removeItem(STORAGE_KEY)
  }, [])

  return (
    <AuthContext.Provider value={{ user, loading, login, logout }}>
      {children}
    </AuthContext.Provider>
  )
}

export function useAuth() {
  return useContext(AuthContext)
}
