import { useState } from 'react'
import { useAuth } from '../contexts/AuthContext'

export default function Login() {
  const { login } = useAuth()
  const [username, setUsername] = useState('')
  const [password, setPassword] = useState('')
  const [error, setError]       = useState('')
  const [loading, setLoading]   = useState(false)
  const [showPass, setShowPass] = useState(false)

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    if (!username.trim() || !password) { setError('กรุณากรอก Username และ Password'); return }
    setLoading(true); setError('')
    const err = await login(username, password)
    if (err) { setError(err); setLoading(false) }
  }

  const tealGrad = 'linear-gradient(135deg, #2FA99E 0%, #3DBFB4 100%)'

  return (
    <div className="min-h-screen flex bg-white">
      {/* ── Left panel: branding ───────────────────────────────── */}
      <div className="hidden lg:flex lg:w-1/2 relative overflow-hidden flex-col justify-between p-14 text-white">
        {/* Background image */}
        <div
          className="absolute inset-0 bg-cover bg-center"
          style={{ backgroundImage: 'url(https://images.unsplash.com/photo-1545324418-cc1a3fa10c00?auto=format&fit=crop&w=1600&q=80)' }}
        />
        {/* Gradient overlay for readability */}
        <div
          className="absolute inset-0"
          style={{ background: 'linear-gradient(135deg, rgba(31,122,115,0.92) 0%, rgba(47,169,158,0.85) 50%, rgba(61,191,180,0.80) 100%)' }}
        />
        {/* Extra dark gradient at bottom for footer readability */}
        <div className="absolute inset-x-0 bottom-0 h-48 bg-gradient-to-t from-black/40 to-transparent" />

        {/* Top: logo + brand name */}
        <div className="relative z-10 flex items-center gap-3">
          <div className="bg-white rounded-2xl p-2.5 shadow-lg">
            <img src="/sena-logo.png" alt="SENA" className="h-10 w-auto" />
          </div>
          <div>
            <div className="text-xl font-bold tracking-tight">SENA Development</div>
            <div className="text-xs text-white/70">Warranty Management System</div>
          </div>
        </div>

        {/* Middle: headline */}
        <div className="relative z-10 space-y-5">
          <h1 className="text-4xl font-bold leading-tight tracking-tight">
            ระบบจัดการ<br />ฐานข้อมูลประกัน
          </h1>
          <p className="text-white/80 text-base leading-relaxed max-w-md">
            จัดการสิทธิประกันของยูนิตและโครงการ ครอบคลุมทั้ง SENA · LivNex · RentNex
            ทั้งบ้านและคอนโด ในระบบเดียว
          </p>
          <div className="flex gap-3 pt-2">
            {['SENA', 'LivNex', 'RentNex'].map(b => (
              <span key={b} className="px-3 py-1 rounded-full bg-white/15 backdrop-blur-sm text-xs font-semibold border border-white/20">
                {b}
              </span>
            ))}
          </div>
        </div>

        {/* Bottom: footer */}
        <div className="relative z-10 text-xs text-white/60">
          © {new Date().getFullYear()} SENA Development Public Co., Ltd.
        </div>
      </div>

      {/* ── Right panel: login form ────────────────────────────── */}
      <div className="w-full lg:w-1/2 flex items-center justify-center p-6 lg:p-14 bg-slate-50/50">
        <div className="w-full max-w-md">
          {/* Mobile-only logo */}
          <div className="lg:hidden text-center mb-8">
            <img src="/sena-logo.png" alt="SENA" className="h-14 w-auto mx-auto mb-3" />
            <h1 className="text-lg font-bold text-slate-800">Warranty Management</h1>
          </div>

          <div className="mb-8">
            <h2 className="text-3xl font-bold text-slate-900 tracking-tight">ยินดีต้อนรับ</h2>
            <p className="text-slate-500 text-sm mt-2">กรุณาเข้าสู่ระบบเพื่อใช้งาน</p>
          </div>

          <form onSubmit={handleSubmit} className="space-y-4">
            {error && (
              <div className="bg-red-50 border border-red-200 text-red-700 text-sm px-4 py-3 rounded-xl flex items-start gap-2">
                <svg className="w-4 h-4 shrink-0 mt-0.5" fill="none" viewBox="0 0 24 24" stroke="currentColor" strokeWidth={2}>
                  <circle cx="12" cy="12" r="10" />
                  <path strokeLinecap="round" strokeLinejoin="round" d="M12 8v4M12 16h.01" />
                </svg>
                {error}
              </div>
            )}

            <div>
              <label className="block text-xs font-semibold text-slate-600 mb-1.5 uppercase tracking-wider">Username</label>
              <div className="relative">
                <span className="absolute left-4 top-1/2 -translate-y-1/2 text-slate-400">
                  <svg className="w-4 h-4" fill="none" viewBox="0 0 24 24" stroke="currentColor" strokeWidth={1.8}>
                    <path strokeLinecap="round" strokeLinejoin="round" d="M16 7a4 4 0 11-8 0 4 4 0 018 0zM12 14a7 7 0 00-7 7h14a7 7 0 00-7-7z" />
                  </svg>
                </span>
                <input
                  autoFocus type="text" value={username}
                  onChange={e => setUsername(e.target.value)}
                  onFocus={e => (e.target.style.borderColor = '#3DBFB4')}
                  onBlur={e => (e.target.style.borderColor = '#e2e8f0')}
                  className="w-full border-2 border-slate-200 rounded-xl pl-11 pr-4 py-3 text-sm font-mono outline-none transition-colors bg-white"
                  placeholder="กรอก username" autoComplete="username"
                />
              </div>
            </div>

            <div>
              <label className="block text-xs font-semibold text-slate-600 mb-1.5 uppercase tracking-wider">Password</label>
              <div className="relative">
                <span className="absolute left-4 top-1/2 -translate-y-1/2 text-slate-400">
                  <svg className="w-4 h-4" fill="none" viewBox="0 0 24 24" stroke="currentColor" strokeWidth={1.8}>
                    <rect x="5" y="11" width="14" height="10" rx="2" />
                    <path strokeLinecap="round" strokeLinejoin="round" d="M8 11V7a4 4 0 018 0v4" />
                  </svg>
                </span>
                <input
                  type={showPass ? 'text' : 'password'} value={password}
                  onChange={e => setPassword(e.target.value)}
                  onFocus={e => (e.target.style.borderColor = '#3DBFB4')}
                  onBlur={e => (e.target.style.borderColor = '#e2e8f0')}
                  className="w-full border-2 border-slate-200 rounded-xl pl-11 pr-12 py-3 text-sm outline-none transition-colors bg-white"
                  placeholder="••••••••" autoComplete="current-password"
                />
                <button
                  type="button" onClick={() => setShowPass(v => !v)}
                  className="absolute right-3.5 top-1/2 -translate-y-1/2 text-slate-400 hover:text-slate-600 transition-colors"
                  aria-label={showPass ? 'Hide password' : 'Show password'}
                >
                  {showPass
                    ? <svg className="w-5 h-5" fill="none" viewBox="0 0 24 24" stroke="currentColor" strokeWidth={2}><path strokeLinecap="round" strokeLinejoin="round" d="M13.875 18.825A10.05 10.05 0 0112 19c-4.478 0-8.268-2.943-9.543-7a9.97 9.97 0 011.563-3.029m5.858.908a3 3 0 114.243 4.243M9.878 9.878l4.242 4.242M9.88 9.88l-3.29-3.29m7.532 7.532l3.29 3.29M3 3l3.59 3.59m0 0A9.953 9.953 0 0112 5c4.478 0 8.268 2.943 9.543 7a10.025 10.025 0 01-4.132 5.411m0 0L21 21" /></svg>
                    : <svg className="w-5 h-5" fill="none" viewBox="0 0 24 24" stroke="currentColor" strokeWidth={2}><path strokeLinecap="round" strokeLinejoin="round" d="M15 12a3 3 0 11-6 0 3 3 0 016 0z" /><path strokeLinecap="round" strokeLinejoin="round" d="M2.458 12C3.732 7.943 7.523 5 12 5c4.478 0 8.268 2.943 9.542 7-1.274 4.057-5.064 7-9.542 7-4.477 0-8.268-2.943-9.542-7z" /></svg>
                  }
                </button>
              </div>
            </div>

            <button
              type="submit" disabled={loading}
              className="w-full py-3.5 rounded-xl text-sm font-bold text-white flex items-center justify-center gap-2 mt-6 disabled:opacity-60 hover:opacity-95 active:translate-y-px transition-all"
              style={{ background: tealGrad, boxShadow: '0 8px 20px rgba(47,169,158,0.35)' }}
            >
              {loading
                ? <><div className="w-4 h-4 border-2 border-white/40 border-t-white rounded-full animate-spin" />กำลังเข้าสู่ระบบ...</>
                : <>เข้าสู่ระบบ
                    <svg className="w-4 h-4" fill="none" viewBox="0 0 24 24" stroke="currentColor" strokeWidth={2.5}>
                      <path strokeLinecap="round" strokeLinejoin="round" d="M13 7l5 5m0 0l-5 5m5-5H6" />
                    </svg>
                  </>
              }
            </button>
          </form>

          <p className="text-center text-xs text-slate-400 mt-10">
            SENA Development Co., Ltd. · Warranty Management System
          </p>
        </div>
      </div>
    </div>
  )
}
