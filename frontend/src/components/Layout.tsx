import { Outlet, NavLink, useLocation } from 'react-router-dom'
import { useAuth } from '../contexts/AuthContext'

// ── SVG icons ────────────────────────────────────────────────────────────────
const IconShield = () => (
  <svg className="w-5 h-5 shrink-0" fill="none" stroke="currentColor" strokeWidth={1.8} viewBox="0 0 24 24">
    <path strokeLinecap="round" strokeLinejoin="round" d="M12 3l7.5 3.5v5c0 4.5-3 8.5-7.5 10C7 19.5 4 15.5 4 11.5v-5L12 3z" />
    <path strokeLinecap="round" strokeLinejoin="round" d="M9 12l2 2 4-4" />
  </svg>
)
const IconBuilding = () => (
  <svg className="w-5 h-5 shrink-0" fill="none" stroke="currentColor" strokeWidth={1.8} viewBox="0 0 24 24">
    <path strokeLinecap="round" strokeLinejoin="round" d="M3 21h18M9 21V7l7-4v18M9 7H5v14" />
    <path strokeLinecap="round" strokeLinejoin="round" d="M13 10h2m-2 4h2m-2 4h2" />
  </svg>
)
const IconSettings = () => (
  <svg className="w-5 h-5 shrink-0" fill="none" stroke="currentColor" strokeWidth={1.8} viewBox="0 0 24 24">
    <circle cx="12" cy="12" r="3" />
    <path strokeLinecap="round" strokeLinejoin="round" d="M19.4 15a1.65 1.65 0 00.33 1.82l.06.06a2 2 0 010 2.83 2 2 0 01-2.83 0l-.06-.06a1.65 1.65 0 00-1.82-.33 1.65 1.65 0 00-1 1.51V21a2 2 0 01-2 2 2 2 0 01-2-2v-.09A1.65 1.65 0 009 19.4a1.65 1.65 0 00-1.82.33l-.06.06a2 2 0 01-2.83-2.83l.06-.06A1.65 1.65 0 004.68 15a1.65 1.65 0 00-1.51-1H3a2 2 0 01-2-2 2 2 0 012-2h.09A1.65 1.65 0 004.6 9a1.65 1.65 0 00-.33-1.82l-.06-.06a2 2 0 012.83-2.83l.06.06A1.65 1.65 0 009 4.68a1.65 1.65 0 001-1.51V3a2 2 0 012-2 2 2 0 012 2v.09a1.65 1.65 0 001 1.51 1.65 1.65 0 001.82-.33l.06-.06a2 2 0 012.83 2.83l-.06.06A1.65 1.65 0 0019.4 9a1.65 1.65 0 001.51 1H21a2 2 0 012 2 2 2 0 01-2 2h-.09a1.65 1.65 0 00-1.51 1z" />
  </svg>
)
const IconClipboard = () => (
  <svg className="w-5 h-5 shrink-0" fill="none" stroke="currentColor" strokeWidth={1.8} viewBox="0 0 24 24">
    <path strokeLinecap="round" strokeLinejoin="round" d="M9 5H7a2 2 0 00-2 2v12a2 2 0 002 2h10a2 2 0 002-2V7a2 2 0 00-2-2h-2" />
    <rect x="9" y="3" width="6" height="4" rx="1" />
    <path strokeLinecap="round" strokeLinejoin="round" d="M9 12h6M9 16h4" />
  </svg>
)

const NAV_ITEMS = [
  { to: '/warranty',    label: 'ประกันห้อง/บ้าน',   Icon: IconShield,    desc: 'ตรวจสอบ & ขยายประกัน' },
  { to: '/common-area', label: 'ประกันส่วนกลาง',   Icon: IconBuilding,  desc: 'ประกันพื้นที่ส่วนกลาง' },
  { to: '/settings',    label: 'ตั้งค่าข้อมูล',     Icon: IconSettings,  desc: 'จัดการข้อมูลหลัก' },
  { to: '/audit-log',   label: 'ประวัติดำเนินการ',  Icon: IconClipboard, desc: 'บันทึกทุกการเปลี่ยนแปลง' },
]

const PAGE_TITLES: Record<string, { title: string; subtitle: string }> = {
  '/warranty/unit': { title: 'รายละเอียดยูนิต',     subtitle: 'ข้อมูลประกัน ประวัติการขยาย และแก้ไขวันหมดอายุ' },
  '/warranty':      { title: 'ประกันห้อง/บ้าน',     subtitle: 'ตรวจสอบ ค้นหา และขยายระยะเวลาประกัน' },
  '/common-area':   { title: 'ประกันส่วนกลาง',      subtitle: 'ติดตามสถานะประกันพื้นที่ส่วนกลางของโครงการ' },
  '/settings':      { title: 'ตั้งค่าข้อมูล',        subtitle: 'จัดการข้อมูลหลักของระบบ — โครงการ, ยูนิต, Product, ประเภทประกัน และอื่น ๆ' },
  '/audit-log':     { title: 'ประวัติการดำเนินการ',  subtitle: 'บันทึกการเปลี่ยนแปลงทั้งหมดในระบบ (Audit Log)' },
}

export default function Layout() {
  const location = useLocation()
  const { user, logout } = useAuth()
  const parts = location.pathname.split('/').filter(Boolean)
  const path3 = '/' + parts.slice(0, 3).join('/')
  const path2 = '/' + parts.slice(0, 2).join('/')
  const path1 = '/' + (parts[0] ?? '')
  const page = PAGE_TITLES[path3] ?? PAGE_TITLES[path2] ?? PAGE_TITLES[path1] ?? { title: 'SENA Warranty', subtitle: '' }

  return (
    <div className="min-h-screen flex bg-gray-50">

      {/* ── Sidebar ─────────────────────────────────────────────── */}
      <aside
        className="w-60 flex flex-col shrink-0 sticky top-0 h-screen"
        style={{ background: 'linear-gradient(180deg, #0a1628 0%, #0d1f3c 100%)' }}
      >
        {/* Logo area */}
        <div className="px-5 pt-5 pb-4" style={{ borderBottom: '1px solid rgba(255,255,255,0.07)' }}>
          <div className="flex items-center gap-3">
            <img src="/sena-logo.jpg" alt="SENA" className="h-9 w-auto shrink-0 rounded" />
            <div>
              <div className="text-white font-bold text-sm leading-tight tracking-wide">WARRANTY</div>
              <div className="text-xs leading-tight mt-0.5" style={{ color: '#4ECAC0' }}>Management System</div>
            </div>
          </div>
        </div>

        {/* Nav */}
        <nav className="flex-1 px-3 py-4 space-y-0.5 overflow-y-auto">
          <p className="text-[10px] font-semibold uppercase tracking-widest px-3 pb-3" style={{ color: 'rgba(255,255,255,0.3)' }}>เมนูหลัก</p>
          {NAV_ITEMS.map(item => (
            <NavLink
              key={item.to}
              to={item.to}
              end={item.to === '/warranty'}
              className={({ isActive }) => {
                const active = isActive || (item.to !== '/warranty' && location.pathname.startsWith(item.to))
                return `flex items-center gap-3 px-3 py-2.5 rounded-lg transition-all duration-150 group relative ${
                  active ? 'text-white' : 'text-slate-400 hover:text-white'
                }`
              }}
              style={({ isActive }) => {
                const active = isActive || (item.to !== '/warranty' && location.pathname.startsWith(item.to))
                return active
                  ? { background: 'rgba(78,202,192,0.15)', borderLeft: '3px solid #4ECAC0', paddingLeft: '9px' }
                  : { borderLeft: '3px solid transparent', paddingLeft: '9px' }
              }}
            >
              {({ isActive }) => {
                const active = isActive || (item.to !== '/warranty' && location.pathname.startsWith(item.to))
                return (
                  <>
                    <span style={{ color: active ? '#4ECAC0' : 'rgba(255,255,255,0.45)' }} className="group-hover:!text-white transition-colors">
                      <item.Icon />
                    </span>
                    <span className="font-medium text-[13.5px] leading-tight">{item.label}</span>
                  </>
                )
              }}
            </NavLink>
          ))}
        </nav>

        {/* User footer */}
        <div className="px-3 py-3 mx-2 mb-3 rounded-xl" style={{ background: 'rgba(255,255,255,0.05)', border: '1px solid rgba(255,255,255,0.07)' }}>
          <div className="flex items-center gap-2.5">
            <div
              className="w-8 h-8 rounded-lg flex items-center justify-center text-sm font-bold text-white shrink-0"
              style={{ background: 'linear-gradient(135deg, #2FA99E, #0D2220)' }}
            >
              {user?.display_name?.[0]?.toUpperCase() ?? 'U'}
            </div>
            <div className="min-w-0 flex-1">
              <div className="text-[13px] font-semibold text-white truncate leading-tight">{user?.display_name}</div>
              <div className="text-[11px] mt-0.5 truncate" style={{ color: '#4ECAC0' }}>{user?.role}</div>
            </div>
            <button
              onClick={logout}
              title="ออกจากระบบ"
              aria-label="ออกจากระบบ"
              className="w-7 h-7 rounded-lg flex items-center justify-center transition-colors shrink-0 text-white/35 hover:text-red-400"
            >
              <svg className="w-4 h-4" fill="none" viewBox="0 0 24 24" stroke="currentColor" strokeWidth={2}>
                <path strokeLinecap="round" strokeLinejoin="round" d="M17 16l4-4m0 0l-4-4m4 4H7m6 4v1a3 3 0 01-3 3H6a3 3 0 01-3-3V7a3 3 0 013-3h4a3 3 0 013 3v1" />
              </svg>
            </button>
          </div>
        </div>
      </aside>

      {/* ── Main content ────────────────────────────────────────── */}
      <div className="flex-1 flex flex-col min-w-0 min-h-screen">

        {/* Topbar */}
        <header className="bg-white shrink-0 flex items-center justify-between px-8 py-4" style={{ borderBottom: '1px solid #e5e7eb', boxShadow: '0 1px 3px rgba(0,0,0,0.06)' }}>
          <div>
            <h1 className="text-[17px] font-bold text-gray-900 leading-tight">{page.title}</h1>
            <p className="text-xs text-gray-400 mt-0.5">{page.subtitle}</p>
          </div>
        </header>

        {/* Page content */}
        <main className="flex-1 p-6 lg:p-8 overflow-auto">
          <Outlet />
        </main>
      </div>
    </div>
  )
}
