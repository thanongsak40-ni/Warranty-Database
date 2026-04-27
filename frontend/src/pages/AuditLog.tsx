import { useEffect, useState, useMemo } from 'react'
import { supabase } from '../lib/supabase'
import type { AuditLog as AuditLogType } from '../types'
import Pagination from '../components/Pagination'

type IconNode = React.ReactNode

const ICON_CLS = 'w-3.5 h-3.5'

const ICONS: Record<string, IconNode> = {
  building:  <svg className={ICON_CLS} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M6 22V4a2 2 0 0 1 2-2h8a2 2 0 0 1 2 2v18Z"/><path d="M6 12H4a2 2 0 0 0-2 2v8h4"/><path d="M18 9h2a2 2 0 0 1 2 2v11h-4"/><path d="M10 6h4"/><path d="M10 10h4"/><path d="M10 14h4"/><path d="M10 18h4"/></svg>,
  home:      <svg className={ICON_CLS} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M3 9.5 12 3l9 6.5V21a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2Z"/><path d="M9 22V12h6v10"/></svg>,
  shield:    <svg className={ICON_CLS} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10Z"/></svg>,
  edit:      <svg className={ICON_CLS} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M12 20h9"/><path d="M16.5 3.5a2.121 2.121 0 0 1 3 3L7 19l-4 1 1-4Z"/></svg>,
  tag:       <svg className={ICON_CLS} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M20.59 13.41 13.42 20.58a2 2 0 0 1-2.83 0L2 12V2h10l8.59 8.59a2 2 0 0 1 0 2.82Z"/><circle cx="7" cy="7" r="1.5"/></svg>,
  building2: <svg className={ICON_CLS} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><rect x="4" y="2" width="16" height="20" rx="2"/><path d="M9 22v-4h6v4"/><path d="M8 6h.01"/><path d="M16 6h.01"/><path d="M12 6h.01"/><path d="M8 10h.01"/><path d="M16 10h.01"/><path d="M12 10h.01"/><path d="M8 14h.01"/><path d="M16 14h.01"/><path d="M12 14h.01"/></svg>,
  badge:     <svg className={ICON_CLS} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M3.85 8.62a4 4 0 0 1 4.78-4.77 4 4 0 0 1 6.74 0 4 4 0 0 1 4.78 4.78 4 4 0 0 1 0 6.74 4 4 0 0 1-4.77 4.78 4 4 0 0 1-6.75 0 4 4 0 0 1-4.78-4.77 4 4 0 0 1 0-6.76Z"/></svg>,
  wrench:    <svg className={ICON_CLS} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M14.7 6.3a1 1 0 0 0 0 1.4l1.6 1.6a1 1 0 0 0 1.4 0l3.77-3.77a6 6 0 0 1-7.94 7.94l-6.91 6.91a2.12 2.12 0 0 1-3-3l6.91-6.91a6 6 0 0 1 7.94-7.94l-3.76 3.76Z"/></svg>,
  scroll:    <svg className={ICON_CLS} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M8 21h12a2 2 0 0 0 2-2v-2H10v2a2 2 0 1 1-4 0V5a2 2 0 1 0-4 0v3h4"/><path d="M19 17V5a2 2 0 0 0-2-2H4"/></svg>,
  list:      <svg className={ICON_CLS} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><line x1="8" y1="6" x2="21" y2="6"/><line x1="8" y1="12" x2="21" y2="12"/><line x1="8" y1="18" x2="21" y2="18"/><line x1="3" y1="6" x2="3.01" y2="6"/><line x1="3" y1="12" x2="3.01" y2="12"/><line x1="3" y1="18" x2="3.01" y2="18"/></svg>,
  file:      <svg className={ICON_CLS} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8Z"/><polyline points="14 2 14 8 20 8"/></svg>,
}

const TABLE_LABELS: Record<string, { label: string; icon: IconNode; cls: string }> = {
  projects:                    { label: 'โครงการ',          icon: ICONS.building,  cls: 'text-amber-600 bg-amber-50' },
  units:                       { label: 'ยูนิต',            icon: ICONS.home,      cls: 'text-blue-600 bg-blue-50' },
  unit_warranty_coverages:     { label: 'ประกันยูนิต',      icon: ICONS.shield,    cls: 'text-emerald-600 bg-emerald-50' },
  warranty_extensions:         { label: 'ขยายประกัน',       icon: ICONS.edit,      cls: 'text-purple-600 bg-purple-50' },
  product:                     { label: 'Product',          icon: ICONS.tag,       cls: 'text-pink-600 bg-pink-50' },
  property_types:              { label: 'ประเภทอสังหา',     icon: ICONS.building2, cls: 'text-indigo-600 bg-indigo-50' },
  warranty_types:              { label: 'ประเภทประกัน',     icon: ICONS.badge,     cls: 'text-teal-600 bg-teal-50' },
  repair_items:                { label: 'รายการซ่อม',       icon: ICONS.wrench,    cls: 'text-orange-600 bg-orange-50' },
  warranty_versions:    { label: 'Warranty Version', icon: ICONS.scroll,    cls: 'text-violet-600 bg-violet-50' },
  warranty_policy_rules:       { label: 'กฎประกัน',         icon: ICONS.list,      cls: 'text-cyan-600 bg-cyan-50' },
}

const DEFAULT_TABLE = { icon: ICONS.file, cls: 'text-slate-500 bg-slate-100' }

const ACTION_LABELS: Record<string, { label: string; cls: string }> = {
  INSERT: { label: 'เพิ่ม',   cls: 'bg-green-100 text-green-700' },
  UPDATE: { label: 'แก้ไข',   cls: 'bg-blue-100 text-blue-700' },
  DELETE: { label: 'ลบ',      cls: 'bg-red-100 text-red-700' },
}

function formatDateTime(d: string) {
  const dt = new Date(d)
  return dt.toLocaleDateString('th-TH', { day: 'numeric', month: 'short', year: '2-digit' }) +
    ' ' + dt.toLocaleTimeString('th-TH', { hour: '2-digit', minute: '2-digit' })
}

function JsonDiff({ label, data }: { label: string; data: Record<string, unknown> | null }) {
  if (!data) return null
  const entries = Object.entries(data).filter(([k]) => !['created_at', 'updated_at', 'computed_at'].includes(k))
  if (entries.length === 0) return null
  return (
    <div>
      <p className="text-[10px] font-bold text-slate-600 uppercase mb-1">{label}</p>
      <div className="bg-slate-50 rounded-lg p-2 text-xs font-mono space-y-0.5 max-h-40 overflow-auto">
        {entries.map(([k, v]) => (
          <div key={k} className="flex gap-2">
            <span className="text-slate-600 shrink-0">{k}:</span>
            <span className="text-slate-700 truncate">{v === null ? <span className="text-slate-500">null</span> : String(v)}</span>
          </div>
        ))}
      </div>
    </div>
  )
}

export default function AuditLog() {
  const [logs, setLogs] = useState<AuditLogType[]>([])
  const [loading, setLoading] = useState(true)
  const [tableFilter, setTableFilter] = useState('')
  const [actionFilter, setActionFilter] = useState('')
  const [search, setSearch] = useState('')
  const [expandedId, setExpandedId] = useState<string | null>(null)
  const [limit, setLimit] = useState(200)
  const [page, setPage] = useState(1)

  useEffect(() => {
    async function load() {
      setLoading(true)
      let q = supabase.from('audit_log').select('*').order('changed_at', { ascending: false }).limit(limit)
      if (tableFilter) q = q.eq('table_name', tableFilter)
      if (actionFilter) q = q.eq('action', actionFilter)
      const { data } = await q
      setLogs(data ?? [])
      setLoading(false)
    }
    load()
  }, [tableFilter, actionFilter, limit])

  const filtered = useMemo(() => {
    setPage(1)
    if (!search) return logs
    const s = search.toLowerCase()
    return logs.filter(l =>
      l.table_name.includes(s) ||
      l.record_id.includes(s) ||
      (l.changed_by ?? '').toLowerCase().includes(s) ||
      JSON.stringify(l.new_data ?? {}).toLowerCase().includes(s)
    )
  }, [logs, search])

  const PAGE_SIZE = 10
  const paged = filtered.slice((page - 1) * PAGE_SIZE, page * PAGE_SIZE)

  const tableNames = useMemo(() => [...new Set(logs.map(l => l.table_name))].sort(), [logs])

  return (
    <div className="space-y-5">
      {/* Toolbar */}
      <div className="flex items-center gap-3 flex-wrap">
        <select value={tableFilter} onChange={e => setTableFilter(e.target.value)}
          className="border border-slate-200 rounded-xl px-3.5 py-2 text-xs font-medium focus:outline-none focus:ring-2 focus:ring-blue-500 bg-white">
          <option value="">ทุกตาราง</option>
          {tableNames.map(t => <option key={t} value={t}>{TABLE_LABELS[t]?.label ?? t}</option>)}
        </select>
        <select value={actionFilter} onChange={e => setActionFilter(e.target.value)}
          className="border border-slate-200 rounded-xl px-3.5 py-2 text-xs font-medium focus:outline-none focus:ring-2 focus:ring-blue-500 bg-white">
          <option value="">ทุก Action</option>
          <option value="INSERT">เพิ่ม (INSERT)</option>
          <option value="UPDATE">แก้ไข (UPDATE)</option>
          <option value="DELETE">ลบ (DELETE)</option>
        </select>
        <div className="relative">
          <span className="absolute left-3 top-1/2 -translate-y-1/2 text-slate-300 text-xs">🔍</span>
          <input type="text" placeholder="ค้นหา..." value={search} onChange={e => setSearch(e.target.value)}
            className="pl-8 pr-3 py-2 border border-slate-200 rounded-xl text-xs focus:outline-none focus:ring-2 focus:ring-blue-500 w-56" />
        </div>

        <div className="ml-auto flex items-center gap-2">
          <span className="text-xs text-slate-600">{filtered.length} รายการ</span>
          <select value={limit} onChange={e => setLimit(Number(e.target.value))}
            className="border border-slate-200 rounded-xl px-3 py-2 text-xs focus:outline-none focus:ring-2 focus:ring-blue-500 bg-white">
            <option value={50}>50 ล่าสุด</option>
            <option value={100}>100 ล่าสุด</option>
            <option value={500}>500 ล่าสุด</option>
            <option value={1000}>1000 ล่าสุด</option>
          </select>
        </div>
      </div>

      {/* Table */}
      <div className="bg-white rounded-2xl border border-slate-200 shadow-sm overflow-hidden">
        {loading ? (
          <div className="flex items-center justify-center h-48">
            <div className="flex flex-col items-center gap-2">
              <div className="w-6 h-6 border-2 border-blue-500 border-t-transparent rounded-full animate-spin" />
              <span className="text-slate-400 text-xs">กำลังโหลด...</span>
            </div>
          </div>
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full text-sm">
              <thead className="bg-slate-50 border-b border-slate-100 sticky top-0">
                <tr className="text-slate-600 text-xs">
                  <th className="text-left px-4 py-3 font-semibold uppercase tracking-wide w-8"></th>
                  <th className="text-left px-4 py-3 font-semibold uppercase tracking-wide">เวลา</th>
                  <th className="text-left px-4 py-3 font-semibold uppercase tracking-wide">ตาราง</th>
                  <th className="text-left px-4 py-3 font-semibold uppercase tracking-wide w-20">Action</th>
                  <th className="text-left px-4 py-3 font-semibold uppercase tracking-wide">Record ID</th>
                  <th className="text-left px-4 py-3 font-semibold uppercase tracking-wide">ดำเนินการโดย</th>
                  <th className="text-left px-4 py-3 font-semibold uppercase tracking-wide">สรุปการเปลี่ยนแปลง</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-50">
                {filtered.length === 0 && <tr><td colSpan={7} className="text-center py-16 text-slate-500 text-sm">ไม่พบข้อมูล</td></tr>}
                {paged.map(log => {
                  const tbl = TABLE_LABELS[log.table_name]
                  const act = ACTION_LABELS[log.action]
                  const expanded = expandedId === log.id
                  // compute changed fields summary
                  let summary = ''
                  if (log.action === 'UPDATE' && log.old_data && log.new_data) {
                    const changes = Object.keys(log.new_data).filter(k =>
                      !['updated_at', 'computed_at'].includes(k) &&
                      JSON.stringify(log.old_data![k]) !== JSON.stringify(log.new_data![k])
                    )
                    summary = changes.length > 0 ? changes.join(', ') : '(ไม่มีการเปลี่ยนแปลง)'
                  } else if (log.action === 'INSERT' && log.new_data) {
                    const d = log.new_data
                    summary = (d.name_th ?? d.unit_number ?? d.project_code ?? d.version_code ?? log.record_id.slice(0, 8)) as string
                  }

                  return (
                    <>
                      <tr key={log.id}
                        onClick={() => setExpandedId(expanded ? null : log.id)}
                        className={`hover:bg-slate-50/60 transition-colors cursor-pointer ${expanded ? 'bg-blue-50/30' : ''}`}
                      >
                        <td className="pl-4 py-3 text-slate-500 text-xs">{expanded ? '▼' : '▶'}</td>
                        <td className="px-4 py-3 text-slate-500 text-xs whitespace-nowrap font-mono">{formatDateTime(log.changed_at)}</td>
                        <td className="px-4 py-3">
                          <span className="inline-flex items-center gap-2 text-xs">
                            <span className={`inline-flex items-center justify-center w-6 h-6 rounded-lg ${tbl?.cls ?? DEFAULT_TABLE.cls}`}>
                              {tbl?.icon ?? DEFAULT_TABLE.icon}
                            </span>
                            <span className="font-medium text-slate-700">{tbl?.label ?? log.table_name}</span>
                          </span>
                        </td>
                        <td className="px-4 py-3">
                          <span className={`px-2 py-0.5 rounded-full text-[11px] font-bold ${act?.cls ?? 'bg-slate-100 text-slate-500'}`}>{act?.label ?? log.action}</span>
                        </td>
                        <td className="px-4 py-3 font-mono text-[11px] text-slate-600">{log.record_id.slice(0, 8)}…</td>
                        <td className="px-4 py-3 text-slate-700 text-xs">{log.changed_by ?? <span className="text-slate-500">system</span>}</td>
                        <td className="px-4 py-3 text-slate-500 text-xs max-w-xs truncate" title={summary}>{summary}</td>
                      </tr>
                      {expanded && (
                        <tr key={log.id + '-detail'}>
                          <td colSpan={7} className="px-6 py-4 bg-slate-50/80">
                            <div className="grid grid-cols-2 gap-4 max-w-4xl">
                              <JsonDiff label="ข้อมูลก่อนเปลี่ยน (old)" data={log.old_data} />
                              <JsonDiff label="ข้อมูลหลังเปลี่ยน (new)" data={log.new_data} />
                            </div>
                            <div className="mt-2 text-[10px] text-slate-400 font-mono">ID: {log.record_id}</div>
                          </td>
                        </tr>
                      )}
                    </>
                  )
                })}
              </tbody>
            </table>
          </div>
        )}
        <div className="px-4 py-3 border-t border-slate-100">
          <Pagination total={filtered.length} page={page} pageSize={PAGE_SIZE} onChange={setPage} />
        </div>
      </div>
    </div>
  )
}
