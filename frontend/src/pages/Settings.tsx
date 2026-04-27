import { useEffect, useState, useCallback, useMemo } from 'react'
import { supabase } from '../lib/supabase'
import Pagination from '../components/Pagination'
import type {
  Project, Unit, Product, PropertyType, WarrantyType, AssetScope,
  BaseDateType, RepairItem, WarrantyVersion,
} from '../types'
import Modal from '../components/Modal'
import ConfirmDialog from '../components/ConfirmDialog'
import SearchableSelect from '../components/SearchableSelect'
import { useAuth } from '../contexts/AuthContext'

// ── Tab keys ───────────────────────────────────────────────────
type TabKey =
  | 'projects' | 'units'
  | 'product' | 'property_types'
  | 'warranty_types_unit' | 'warranty_types_common'
  | 'asset_scopes' | 'base_date_types'
  | 'repair_items_unit' | 'repair_items_common'
  | 'warranty_versions' | 'approver_configs'
  | 'users'

// ── SVG Icon helper ────────────────────────────────────────────
function Icon({ d, className = 'w-4 h-4' }: { d: string | string[]; className?: string }) {
  const paths = Array.isArray(d) ? d : [d]
  return (
    <svg className={className} fill="none" stroke="currentColor" strokeWidth={1.7} viewBox="0 0 24 24">
      {paths.map((p, i) => <path key={i} strokeLinecap="round" strokeLinejoin="round" d={p} />)}
    </svg>
  )
}

const Icons: Record<TabKey, React.ReactNode> = {
  projects:              <Icon d={['M19 21V5a2 2 0 00-2-2H7a2 2 0 00-2 2v16', 'M1 21h22', 'M9 21V9h6v12']} />,
  units:                 <Icon d={['M3 9l9-7 9 7v11a2 2 0 01-2 2H5a2 2 0 01-2-2z', 'M9 22V12h6v10']} />,
  product:               <Icon d={['M20.59 13.41l-7.17 7.17a2 2 0 01-2.83 0L2 12V2h10l8.59 8.59a2 2 0 010 2.82z', 'M7 7h.01']} />,
  property_types:        <Icon d={['M3 21h18', 'M9 21V7l7-4v18', 'M9 7H5v14']} />,
  warranty_types_unit:   <Icon d={['M12 3l7.5 3.5v5c0 4.5-3 8.5-7.5 10C4.5 19.5 4 15.5 4 11.5v-5L12 3z', 'M9 12l2 2 4-4']} />,
  warranty_types_common: <Icon d={['M12 3l7.5 3.5v5c0 4.5-3 8.5-7.5 10C4.5 19.5 4 15.5 4 11.5v-5L12 3z', 'M3 21h18']} />,
  asset_scopes:          <Icon d="M4 8V4m0 0h4M4 4l5 5m11-1V4m0 0h-4m4 0l-5 5M4 16v4m0 0h4m-4 0l5-5m11 5l-5-5m5 5v-4m0 4h-4" />,
  base_date_types:       <Icon d={['M8 2v4', 'M16 2v4', 'M3 10h18', 'M5 4h14a2 2 0 012 2v14a2 2 0 01-2 2H5a2 2 0 01-2-2V6a2 2 0 012-2z']} />,
  repair_items_unit:     <Icon d={['M14.7 6.3a1 1 0 000 1.4l1.6 1.6a1 1 0 001.4 0l3.77-3.77a6 6 0 01-7.94 7.94l-6.91 6.91a2.12 2.12 0 01-3-3l6.91-6.91a6 6 0 017.94-7.94l-3.76 3.76z']} />,
  repair_items_common:   <Icon d={['M14.7 6.3a1 1 0 000 1.4l1.6 1.6a1 1 0 001.4 0l3.77-3.77a6 6 0 01-7.94 7.94l-6.91 6.91a2.12 2.12 0 01-3-3l6.91-6.91a6 6 0 017.94-7.94l-3.76 3.76z', 'M3 21h18']} />,
  warranty_versions:       <Icon d={['M9 12h6', 'M9 16h6', 'M13 2H6a2 2 0 00-2 2v16a2 2 0 002 2h12a2 2 0 002-2V9z', 'M13 2v7h7']} />,
  approver_configs:      <Icon d={['M17 21v-2a4 4 0 00-4-4H5a4 4 0 00-4 4v2', 'M9 11a4 4 0 100-8 4 4 0 000 8', 'M23 21v-2a4 4 0 00-3-3.87', 'M16 3.13a4 4 0 010 7.75']} />,
  users:                 <Icon d={['M20 21v-2a4 4 0 00-4-4H8a4 4 0 00-4 4v2', 'M12 11a4 4 0 100-8 4 4 0 000 8', 'M16 11l2 2 4-4']} />,
}

const TAB_LABELS: Record<TabKey, string> = {
  projects:              'โครงการ',
  units:                 'ยูนิต',
  product:               'Product',
  property_types:        'ประเภทอสังหา',
  warranty_types_unit:   'ประเภทประกันห้อง/บ้าน',
  warranty_types_common: 'ประเภทประกันส่วนกลาง',
  asset_scopes:          'ขอบเขตทรัพย์สิน',
  base_date_types:       'ประเภทวันเริ่มนับ',
  repair_items_unit:     'รายการซ่อมห้อง/บ้าน',
  repair_items_common:   'รายการซ่อมส่วนกลาง',
  warranty_versions:       'Warranty Version',
  approver_configs:      'ผู้อนุมัติ',
  users:                 'ผู้ใช้งาน',
}

const TAB_GROUPS: { label: string; items: TabKey[] }[] = [
  { label: 'ข้อมูลหลัก',    items: ['projects', 'units'] },
  { label: 'ข้อมูลอ้างอิง', items: ['product', 'property_types', 'asset_scopes', 'base_date_types'] },
  { label: 'ประเภทประกัน',  items: ['warranty_types_unit', 'warranty_types_common'] },
  { label: 'รายการซ่อม',    items: ['repair_items_unit', 'repair_items_common'] },
  { label: 'นโยบาย',        items: ['warranty_versions', 'approver_configs'] },
  { label: 'ระบบ',          items: ['users'] },
]

// ── Helpers ────────────────────────────────────────────────────
const inputCls = "w-full border border-slate-200 rounded-xl px-3.5 py-2.5 text-sm focus:outline-none focus:ring-2 focus:ring-blue-500 transition-shadow"

function Field({ label, children, required }: { label: string; children: React.ReactNode; required?: boolean }) {
  return (
    <div>
      <label className="block text-xs font-semibold text-slate-500 uppercase tracking-wide mb-1.5">
        {label}{required && <span className="text-red-500 ml-0.5">*</span>}
      </label>
      {children}
    </div>
  )
}

function formatDate(d: string | null | undefined) {
  if (!d) return '—'
  return new Date(d).toLocaleDateString('th-TH', { day: 'numeric', month: 'short', year: '2-digit' })
}

// ── Generic DataTable ──────────────────────────────────────────
const PAGE_SIZE = 10

function DataTable<T extends { id: string }>({
  columns, data, loading, onEdit, onDelete, renderCell,
}: {
  columns: { key: string; label: string; width?: string }[]
  data: T[]
  loading: boolean
  onEdit?: (row: T) => void
  onDelete?: (row: T) => void
  renderCell: (row: T, colKey: string) => React.ReactNode
}) {
  const [page, setPage] = useState(1)
  // Reset to page 1 when data changes
  useEffect(() => { setPage(1) }, [data.length])
  const paged = data.slice((page - 1) * PAGE_SIZE, page * PAGE_SIZE)

  if (loading) return (
    <div className="flex items-center justify-center h-48">
      <div className="flex flex-col items-center gap-2">
        <div className="w-6 h-6 border-2 border-blue-500 border-t-transparent rounded-full animate-spin" />
        <span className="text-slate-400 text-xs">กำลังโหลด...</span>
      </div>
    </div>
  )
  return (
    <div>
      <div className="overflow-x-auto">
        <table className="w-full text-sm">
          <thead className="bg-slate-50 border-b border-slate-100 sticky top-0">
            <tr className="text-slate-600 text-xs">
              {columns.map(c => (
                <th key={c.key} className="text-left px-4 py-3 font-semibold uppercase tracking-wide" style={c.width ? { width: c.width } : undefined}>
                  {c.label}
                </th>
              ))}
              {(onEdit || onDelete) && <th className="px-4 py-3 w-20 text-right">จัดการ</th>}
            </tr>
          </thead>
          <tbody className="divide-y divide-slate-50">
            {paged.length === 0 && (
              <tr><td colSpan={columns.length + 1} className="text-center py-16 text-slate-300 text-sm">ไม่พบข้อมูล</td></tr>
            )}
            {paged.map(row => (
              <tr key={row.id} className="hover:bg-slate-50/60 transition-colors">
                {columns.map(c => (
                  <td key={c.key} className="px-4 py-3">{renderCell(row, c.key)}</td>
                ))}
                {(onEdit || onDelete) && (
                  <td className="px-4 py-3">
                    <div className="flex gap-1 justify-end">
                      {onEdit && (
                        <button
                          onClick={() => onEdit(row)}
                          title="แก้ไข"
                          className="w-7 h-7 flex items-center justify-center rounded-lg text-slate-400 hover:text-blue-600 hover:bg-blue-50 transition-colors"
                        >
                          <svg className="w-3.5 h-3.5" fill="none" stroke="currentColor" strokeWidth={2} viewBox="0 0 24 24">
                            <path strokeLinecap="round" strokeLinejoin="round" d="M11 5H6a2 2 0 00-2 2v11a2 2 0 002 2h11a2 2 0 002-2v-5M18.5 2.5a2.121 2.121 0 013 3L12 15l-4 1 1-4 9.5-9.5z" />
                          </svg>
                        </button>
                      )}
                      {onDelete && (
                        <button
                          onClick={() => onDelete(row)}
                          title="ลบ"
                          className="w-7 h-7 flex items-center justify-center rounded-lg text-slate-400 hover:text-red-600 hover:bg-red-50 transition-colors"
                        >
                          <svg className="w-3.5 h-3.5" fill="none" stroke="currentColor" strokeWidth={2} viewBox="0 0 24 24">
                            <path strokeLinecap="round" strokeLinejoin="round" d="M19 7l-.867 12.142A2 2 0 0116.138 21H7.862a2 2 0 01-1.995-1.858L5 7m5 4v6m4-6v6m1-10V4a1 1 0 00-1-1h-4a1 1 0 00-1 1v3M4 7h16" />
                          </svg>
                        </button>
                      )}
                    </div>
                  </td>
                )}
              </tr>
            ))}
          </tbody>
        </table>
      </div>
      <div className="px-4 pb-3">
        <Pagination total={data.length} page={page} pageSize={PAGE_SIZE} onChange={setPage} />
      </div>
    </div>
  )
}

// ── SimpleTableTab ─────────────────────────────────────────────
function SimpleTableTab({ table, columns, selectQuery, orderBy, filterEq }: {
  table: string
  columns: { key: string; label: string; render?: (row: Record<string, unknown>) => React.ReactNode }[]
  selectQuery?: string
  orderBy?: string
  filterEq?: Record<string, unknown>
}) {
  const [data, setData] = useState<Record<string, unknown>[]>([])
  const [loading, setLoading] = useState(true)
  const [page, setPage] = useState(1)
  const filterKey = filterEq ? JSON.stringify(filterEq) : ''

  useEffect(() => {
    setLoading(true); setPage(1)
    // eslint-disable-next-line @typescript-eslint/no-explicit-any
    let q: any = supabase.from(table).select(selectQuery ?? '*').order(orderBy ?? 'created_at')
    if (filterEq) {
      for (const [col, val] of Object.entries(filterEq)) {
        q = q.eq(col, val)
      }
    }
    q.then(({ data: d }: { data: unknown[] | null }) => {
      setData((d ?? []) as Record<string, unknown>[])
      setLoading(false)
    })
  // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [table, selectQuery, orderBy, filterKey])

  const paged = data.slice((page - 1) * PAGE_SIZE, page * PAGE_SIZE)

  return (
    <div className="bg-white rounded-2xl border border-slate-200 shadow-sm overflow-hidden">
      {loading ? (
        <div className="flex items-center justify-center h-48">
          <div className="w-6 h-6 border-2 border-blue-500 border-t-transparent rounded-full animate-spin" />
        </div>
      ) : (
        <div className="overflow-x-auto">
          <table className="w-full text-sm">
            <thead className="bg-slate-50 border-b border-slate-100 sticky top-0">
              <tr className="text-slate-600 text-xs">
                <th className="text-left px-4 py-3 font-semibold uppercase tracking-wide w-8">#</th>
                {columns.map(c => <th key={c.key} className="text-left px-4 py-3 font-semibold uppercase tracking-wide">{c.label}</th>)}
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-50">
              {paged.length === 0 && <tr><td colSpan={columns.length + 1} className="text-center py-16 text-slate-300 text-sm">ไม่พบข้อมูล</td></tr>}
              {paged.map((row, i) => (
                <tr key={row.id as string} className="hover:bg-slate-50/60 transition-colors">
                  <td className="px-4 py-2.5 text-slate-300 text-xs">{(page - 1) * PAGE_SIZE + i + 1}</td>
                  {columns.map(c => (
                    <td key={c.key} className="px-4 py-2.5 text-slate-700 text-xs">
                      {c.render ? c.render(row) : String(row[c.key] ?? '—')}
                    </td>
                  ))}
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
      <div className="px-4 py-3 border-t border-slate-100">
        <Pagination total={data.length} page={page} pageSize={PAGE_SIZE} onChange={setPage} />
        {data.length <= PAGE_SIZE && <p className="text-xs text-slate-400">{data.length} รายการ</p>}
      </div>
    </div>
  )
}

// ── Reference Data CRUD Tab (add/edit only — no delete) ──────
interface RefField {
  key: string
  label: string
  type?: 'text' | 'textarea' | 'checkbox' | 'tags'
  required?: boolean
  hint?: string
  readOnlyOnEdit?: boolean
  mono?: boolean
}

function RefDataCrudTab({
  table,
  fields,
  columns,
  orderBy = 'name_th',
  addLabel = '+ เพิ่ม',
  modalTitle,
}: {
  table: string
  fields: RefField[]
  columns: { key: string; label: string; width?: string; render?: (row: Record<string, unknown>) => React.ReactNode }[]
  orderBy?: string
  addLabel?: string
  modalTitle?: string
}) {
  type RowT = Record<string, unknown> & { id: string }
  const [data, setData] = useState<RowT[]>([])
  const [loading, setLoading] = useState(true)
  const [modal, setModal] = useState<'add' | 'edit' | null>(null)
  const [editTarget, setEditTarget] = useState<RowT | null>(null)
  const [form, setForm] = useState<Record<string, unknown>>({})
  const [saving, setSaving] = useState(false)
  const [error, setError] = useState('')

  const load = useCallback(async () => {
    setLoading(true)
    const { data: d } = await supabase.from(table).select('*').order(orderBy)
    setData((d ?? []) as RowT[])
    setLoading(false)
  // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [table, orderBy])
  useEffect(() => { load() }, [load])

  function buildEmpty() {
    return Object.fromEntries(fields.map(f => [f.key, f.type === 'checkbox' ? true : '']))
  }

  function openAdd() { setForm(buildEmpty()); setError(''); setEditTarget(null); setModal('add') }
  function openEdit(row: RowT) {
    setEditTarget(row)
    setForm(Object.fromEntries(fields.map(f => {
      const v = row[f.key]
      if (f.type === 'checkbox') return [f.key, !!v]
      if (f.type === 'tags') return [f.key, Array.isArray(v) ? (v as string[]).join(', ') : String(v ?? '')]
      return [f.key, v ?? '']
    })))
    setError(''); setModal('edit')
  }
  async function handleSave() {
    for (const f of fields.filter(f => f.required)) {
      if (!form[f.key]) { setError(`กรุณากรอก ${f.label}`); return }
    }
    setSaving(true); setError('')
    try {
      const payload: Record<string, unknown> = {}
      for (const f of fields) {
        if (f.readOnlyOnEdit && modal === 'edit') continue
        if (f.type === 'checkbox') payload[f.key] = !!form[f.key]
        else if (f.type === 'tags') {
          const raw = String(form[f.key] ?? '').trim()
          payload[f.key] = raw ? raw.split(',').map(s => s.trim()).filter(Boolean) : []
        } else {
          payload[f.key] = String(form[f.key] ?? '').trim() || null
        }
      }
      if (modal === 'add') { const { error: e } = await supabase.from(table).insert(payload); if (e) throw e }
      else if (editTarget) { const { error: e } = await supabase.from(table).update({ ...payload, updated_at: new Date().toISOString() }).eq('id', editTarget.id); if (e) throw e }
      setModal(null); await load()
    } catch (e: unknown) { setError(e instanceof Error ? e.message : 'เกิดข้อผิดพลาด') }
    finally { setSaving(false) }
  }

  return (
    <>
      <div className="flex justify-end mb-4">
        <button onClick={openAdd} className="px-4 py-2 bg-blue-600 hover:bg-blue-700 text-white text-sm font-semibold rounded-xl">{addLabel}</button>
      </div>
      <div className="bg-white rounded-2xl border border-slate-200 shadow-sm overflow-hidden">
        <DataTable
          columns={columns}
          data={data}
          loading={loading}
          onEdit={openEdit}
          renderCell={(row, ck) => {
            const col = columns.find(c => c.key === ck)
            if (col?.render) return col.render(row as Record<string, unknown>)
            const v = (row as Record<string, unknown>)[ck]
            return <span className="text-slate-700 text-sm">{v == null ? '—' : String(v)}</span>
          }}
        />
        <div className="px-4 py-2.5 border-t border-slate-100 text-xs text-slate-400">{data.length} รายการ</div>
      </div>
      <Modal open={modal !== null} title={modal === 'add' ? `เพิ่ม${modalTitle ?? ''}` : `แก้ไข${modalTitle ?? ''}`} onClose={() => setModal(null)}>
        <div className="space-y-4">
          {error && <div className="bg-red-50 border border-red-200 text-red-600 text-sm px-4 py-3 rounded-xl">{error}</div>}
          {fields.map(f => (
            <Field key={f.key} label={f.label} required={f.required}>
              {f.type === 'checkbox'
                ? <label className="flex items-center gap-2 pt-1 cursor-pointer">
                    <input type="checkbox" checked={!!form[f.key]} onChange={e => setForm(p => ({ ...p, [f.key]: e.target.checked }))} className="w-4 h-4 accent-blue-600" />
                    <span className="text-sm text-slate-700">ใช้งาน</span>
                  </label>
                : f.type === 'textarea'
                ? <textarea rows={2} className={inputCls + ' resize-none'} value={String(form[f.key] ?? '')} onChange={e => setForm(p => ({ ...p, [f.key]: e.target.value }))} />
                : <input
                    className={inputCls + (f.mono ? ' font-mono uppercase' : '')}
                    value={String(form[f.key] ?? '')}
                    onChange={e => setForm(p => ({ ...p, [f.key]: e.target.value }))}
                    disabled={!!f.readOnlyOnEdit && modal === 'edit'}
                  />
              }
              {f.hint && <p className="text-xs text-slate-400 mt-1">{f.hint}</p>}
            </Field>
          ))}
          <div className="flex gap-3 justify-end pt-2 border-t border-slate-100">
            <button onClick={() => setModal(null)} className="px-5 py-2.5 text-sm font-semibold text-slate-600 bg-slate-100 hover:bg-slate-200 rounded-xl">ยกเลิก</button>
            <button onClick={handleSave} disabled={saving} className="px-5 py-2.5 text-sm font-semibold text-white bg-blue-600 hover:bg-blue-700 disabled:opacity-50 rounded-xl">{saving ? 'กำลังบันทึก...' : 'บันทึก'}</button>
          </div>
        </div>
      </Modal>
    </>
  )
}

// ══════════════════════════════════════════════════════════════
// PROJECTS TAB
// ══════════════════════════════════════════════════════════════
function ProjectsTab() {
  const [data, setData] = useState<Project[]>([])
  const [propTypes, setPropTypes] = useState<PropertyType[]>([])
  const [search, setSearch] = useState('')
  const [loading, setLoading] = useState(true)
  const [modal, setModal] = useState<'add' | 'edit' | null>(null)
  const [editTarget, setEditTarget] = useState<Project | null>(null)
  const [deleteTarget, setDeleteTarget] = useState<Project | null>(null)
  const [form, setForm] = useState({ project_code: '', name_th: '', name_en: '', property_type_id: '', building_registration_date: '', address: '' })
  const [saving, setSaving] = useState(false)
  const [error, setError] = useState('')

  const load = useCallback(async () => {
    setLoading(true)
    const { data: d } = await supabase.from('projects').select('*, property_types(name_th, name_en)').order('project_code')
    setData(d ?? [])
    setLoading(false)
  }, [])

  useEffect(() => {
    load()
    supabase.from('property_types').select('id, name_th, name_en').then(({ data }) => setPropTypes((data ?? []) as PropertyType[]))
  }, [load])

  const filtered = useMemo(() => data.filter(p =>
    p.project_code.toLowerCase().includes(search.toLowerCase()) ||
    p.name_th.includes(search) ||
    (p.name_en ?? '').toLowerCase().includes(search.toLowerCase())
  ), [data, search])

  function openAdd() { setForm({ project_code: '', name_th: '', name_en: '', property_type_id: '', building_registration_date: '', address: '' }); setError(''); setEditTarget(null); setModal('add') }
  function openEdit(p: Project) {
    setEditTarget(p); setForm({ project_code: p.project_code, name_th: p.name_th, name_en: p.name_en ?? '', property_type_id: p.property_type_id, building_registration_date: p.building_registration_date ?? '', address: p.address ?? '' })
    setError(''); setModal('edit')
  }
  async function handleSave() {
    if (!form.project_code || !form.name_th || !form.property_type_id) { setError('กรุณากรอก Project ID, ชื่อ, ประเภท'); return }
    setSaving(true); setError('')
    try {
      const payload = { project_code: form.project_code.trim().toUpperCase(), name_th: form.name_th.trim(), name_en: form.name_en.trim() || null, property_type_id: form.property_type_id, building_registration_date: form.building_registration_date || null, address: form.address.trim() || null }
      if (modal === 'add') { const { error: e } = await supabase.from('projects').insert(payload); if (e) throw e }
      else if (editTarget) { const { error: e } = await supabase.from('projects').update({ ...payload, updated_at: new Date().toISOString() }).eq('id', editTarget.id); if (e) throw e }
      setModal(null); await load()
    } catch (e: unknown) { setError(e instanceof Error ? e.message : 'เกิดข้อผิดพลาด') }
    finally { setSaving(false) }
  }
  async function handleDelete() {
    if (!deleteTarget) return
    await supabase.from('projects').update({ is_active: false, updated_at: new Date().toISOString() }).eq('id', deleteTarget.id)
    setDeleteTarget(null); await load()
  }
  const f = (k: string, v: string) => setForm(p => ({ ...p, [k]: v }))

  return (
    <>
      <div className="flex items-center justify-between mb-4">
        <input type="text" placeholder="ค้นหาโครงการ..." value={search} onChange={e => setSearch(e.target.value)} className="border border-slate-200 rounded-xl px-4 py-2 text-sm focus:outline-none focus:ring-2 focus:ring-blue-500 w-72" />
        <button onClick={openAdd} className="px-4 py-2 bg-blue-600 hover:bg-blue-700 text-white text-sm font-semibold rounded-xl">+ เพิ่มโครงการ</button>
      </div>
      <div className="bg-white rounded-2xl border border-slate-200 shadow-sm overflow-hidden">
        <DataTable
          columns={[
            { key: 'code',    label: 'Project ID',   width: '100px' },
            { key: 'name',    label: 'ชื่อโครงการ'  },
            { key: 'type',    label: 'ประเภท',       width: '120px' },
            { key: 'regdate', label: 'วันจดทะเบียน', width: '120px' },
            { key: 'address', label: 'ที่อยู่'       },
            { key: 'status',  label: 'สถานะ',        width: '80px'  },
          ]}
          data={filtered}
          loading={loading}
          onEdit={openEdit}
          onDelete={setDeleteTarget}
          renderCell={(row, col) => {
            if (col === 'code')    return <span className="font-mono text-xs font-bold text-blue-700 bg-blue-50 px-2 py-0.5 rounded-lg">{row.project_code}</span>
            if (col === 'name')    return <><div className="font-semibold text-slate-800 text-sm">{row.name_th}</div>{row.name_en && <div className="text-slate-400 text-xs">{row.name_en}</div>}</>
            if (col === 'type')    return <span className="text-slate-600 text-xs">{row.property_types?.name_th ?? '—'}</span>
            if (col === 'regdate') return <span className="text-slate-500 text-xs">{formatDate(row.building_registration_date)}</span>
            if (col === 'address') return <span className="text-slate-500 text-xs max-w-xs truncate block" title={row.address ?? ''}>{row.address ?? '—'}</span>
            if (col === 'status')  return <span className={`inline-flex items-center gap-1.5 px-2.5 py-0.5 rounded-full text-xs font-semibold whitespace-nowrap border ${row.is_active ? 'bg-emerald-50 text-emerald-700 border-emerald-200' : 'bg-slate-100 text-slate-400 border-slate-200'}`}><span className={`w-1.5 h-1.5 rounded-full ${row.is_active ? 'bg-emerald-500' : 'bg-slate-400'}`} />{row.is_active ? 'ใช้งาน' : 'ปิด'}</span>
            return null
          }}
        />
      </div>
      <Modal open={modal !== null} title={modal === 'add' ? 'เพิ่มโครงการ' : 'แก้ไขโครงการ'} onClose={() => setModal(null)}>
        <div className="space-y-4">
          {error && <div className="bg-red-50 border border-red-200 text-red-600 text-sm px-4 py-3 rounded-xl">{error}</div>}
          <div className="grid grid-cols-2 gap-4">
            <Field label="Project ID" required><input className={inputCls + ' font-mono uppercase'} value={form.project_code} onChange={e => f('project_code', e.target.value)} disabled={modal === 'edit'} /></Field>
            <Field label="ประเภทอสังหา" required><select className={inputCls} value={form.property_type_id} onChange={e => f('property_type_id', e.target.value)}><option value="">— เลือก —</option>{propTypes.map(pt => <option key={pt.id} value={pt.id}>{pt.name_th}</option>)}</select></Field>
          </div>
          <Field label="ชื่อโครงการ (ไทย)" required><input className={inputCls} value={form.name_th} onChange={e => f('name_th', e.target.value)} /></Field>
          <Field label="ชื่อโครงการ (EN)"><input className={inputCls} value={form.name_en} onChange={e => f('name_en', e.target.value)} /></Field>
          <Field label="วันจดทะเบียนอาคารชุด"><input type="date" className={inputCls} value={form.building_registration_date} onChange={e => f('building_registration_date', e.target.value)} /></Field>
          <Field label="ที่อยู่"><textarea rows={2} className={inputCls + ' resize-none'} value={form.address} onChange={e => f('address', e.target.value)} /></Field>
          <div className="flex gap-3 justify-end pt-2 border-t border-slate-100">
            <button onClick={() => setModal(null)} className="px-5 py-2.5 text-sm font-semibold text-slate-600 bg-slate-100 hover:bg-slate-200 rounded-xl">ยกเลิก</button>
            <button onClick={handleSave} disabled={saving} className="px-5 py-2.5 text-sm font-semibold text-white bg-blue-600 hover:bg-blue-700 disabled:opacity-50 rounded-xl">{saving ? 'กำลังบันทึก...' : 'บันทึก'}</button>
          </div>
        </div>
      </Modal>
      <ConfirmDialog open={!!deleteTarget} title="ปิดการใช้งาน" message={`ปิดโครงการ "${deleteTarget?.project_code}" ใช่หรือไม่?`} confirmLabel="ปิด" onConfirm={handleDelete} onCancel={() => setDeleteTarget(null)} danger />
    </>
  )
}

// ══════════════════════════════════════════════════════════════
// UNITS TAB
// ══════════════════════════════════════════════════════════════
function UnitsTab() {
  const [data, setData] = useState<Unit[]>([])
  const [projects, setProjects] = useState<{ id: string; project_code: string; name_th: string }[]>([])
  const [warrantyVersions, setWarrantyVersions] = useState<{ id: string; version_code: string }[]>([])
  const [filterProject, setFilterProject] = useState('')
  const [search, setSearch] = useState('')
  const [loading, setLoading] = useState(true)
  const [modal, setModal] = useState<'add' | 'edit' | null>(null)
  const [editTarget, setEditTarget] = useState<Unit | null>(null)
  const [deleteTarget, setDeleteTarget] = useState<Unit | null>(null)
  const EMPTY = { project_id: '', unit_number: '', house_number: '', sale_type: 'sena' as 'sena' | 'livnex' | 'rentnex', warranty_version_id: '', transfer_date: '', move_in_date: '', lease_start_date: '', lease_end_date: '', owner_name: '', owner_contact: '', notes: '' }
  const [form, setForm] = useState(EMPTY)
  const [saving, setSaving] = useState(false)
  const [error, setError] = useState('')

  const load = useCallback(async () => {
    setLoading(true)
    let q = supabase.from('units').select('*, projects(project_code, name_th), warranty_versions(version_code)').eq('is_active', true).order('unit_number')
    if (filterProject) q = q.eq('project_id', filterProject)
    const { data: d } = await q
    setData(d ?? [])
    setLoading(false)
  }, [filterProject])

  useEffect(() => {
    supabase.from('projects').select('id, project_code, name_th').eq('is_active', true).order('project_code').then(({ data }) => setProjects(data ?? []))
    supabase.from('warranty_versions').select('id, version_code').order('version_code', { ascending: false }).then(({ data }) => setWarrantyVersions(data ?? []))
  }, [])
  useEffect(() => { load() }, [load])

  const filtered = useMemo(() => data.filter(u =>
    u.unit_number.toLowerCase().includes(search.toLowerCase()) ||
    (u.house_number ?? '').includes(search) ||
    (u.owner_name ?? '').toLowerCase().includes(search.toLowerCase())
  ), [data, search])

  const projectOptions = useMemo(() => projects.map(p => ({ value: p.id, label: `${p.project_code} – ${p.name_th}` })), [projects])

  const SALE_LABELS: Record<string, { label: string; cls: string }> = {
    sena:    { label: 'SENA',    cls: 'bg-blue-50 text-blue-700'    },
    livnex:  { label: 'LivNex',  cls: 'bg-emerald-50 text-emerald-700' },
    rentnex: { label: 'RentNex', cls: 'bg-orange-50 text-orange-700'   },
  }

  function openAdd() { setForm({ ...EMPTY, project_id: filterProject, warranty_version_id: warrantyVersions[0]?.id ?? '' }); setError(''); setEditTarget(null); setModal('add') }
  function openEdit(u: Unit) {
    setEditTarget(u)
    setForm({ project_id: u.project_id, unit_number: u.unit_number, house_number: u.house_number ?? '', sale_type: u.sale_type, warranty_version_id: u.warranty_version_id, transfer_date: u.transfer_date ?? '', move_in_date: u.move_in_date ?? '', lease_start_date: u.lease_start_date ?? '', lease_end_date: u.lease_end_date ?? '', owner_name: u.owner_name ?? '', owner_contact: u.owner_contact ?? '', notes: u.notes ?? '' })
    setError(''); setModal('edit')
  }
  async function handleSave() {
    if (!form.project_id || !form.unit_number || !form.warranty_version_id) { setError('กรุณาเลือก โครงการ, เลขยูนิต, Warranty Version'); return }
    setSaving(true); setError('')
    try {
      const payload = { project_id: form.project_id, unit_number: form.unit_number.trim(), house_number: form.house_number.trim() || null, sale_type: form.sale_type, warranty_version_id: form.warranty_version_id, transfer_date: form.transfer_date || null, move_in_date: form.move_in_date || null, lease_start_date: form.lease_start_date || null, lease_end_date: form.lease_end_date || null, owner_name: form.owner_name.trim() || null, owner_contact: form.owner_contact.trim() || null, notes: form.notes.trim() || null }
      if (modal === 'add') { const { error: e } = await supabase.from('units').insert(payload); if (e) throw e }
      else if (editTarget) { const { error: e } = await supabase.from('units').update({ ...payload, updated_at: new Date().toISOString() }).eq('id', editTarget.id); if (e) throw e }
      setModal(null); await load()
    } catch (e: unknown) { setError(e instanceof Error ? e.message : 'เกิดข้อผิดพลาด') }
    finally { setSaving(false) }
  }
  async function handleDelete() {
    if (!deleteTarget) return
    await supabase.from('units').update({ is_active: false, updated_at: new Date().toISOString() }).eq('id', deleteTarget.id)
    setDeleteTarget(null); await load()
  }
  const f = (k: string, v: string) => setForm(p => ({ ...p, [k]: v }))
  const st = form.sale_type

  return (
    <>
      <div className="flex items-center gap-3 flex-wrap mb-4">
        <SearchableSelect
          options={projectOptions}
          value={filterProject}
          onChange={setFilterProject}
          allLabel="ทุกโครงการ"
          allowAll
          className="w-72"
        />
        <input type="text" placeholder="ค้นหายูนิต..." value={search} onChange={e => setSearch(e.target.value)} className="border border-slate-200 rounded-xl px-4 py-2 text-sm focus:outline-none focus:ring-2 focus:ring-blue-500 w-64" />
        <button onClick={openAdd} className="ml-auto px-4 py-2 bg-blue-600 hover:bg-blue-700 text-white text-sm font-semibold rounded-xl">+ เพิ่มยูนิต</button>
      </div>
      <div className="bg-white rounded-2xl border border-slate-200 shadow-sm overflow-hidden">
        <DataTable
          columns={[
            { key: 'project', label: 'โครงการ',       width: '120px' },
            { key: 'unit',    label: 'ยูนิต',          width: '80px'  },
            { key: 'house',   label: 'บ้านเลขที่',     width: '90px'  },
            { key: 'brand',   label: 'Product',        width: '80px'  },
            { key: 'policy',  label: 'Warranty',       width: '70px'  },
            { key: 'owner',    label: 'เจ้าของ/ผู้เช่า'               },
            { key: 'contact',  label: 'เบอร์ติดต่อ',    width: '120px' },
            { key: 'transfer', label: 'วันโอน',          width: '100px' },
            { key: 'date',     label: 'วันเข้าอยู่/เช่า', width: '110px' },
          ]}
          data={filtered}
          loading={loading}
          onEdit={openEdit}
          onDelete={setDeleteTarget}
          renderCell={(row, col) => {
            if (col === 'project') return <span className="font-mono text-xs text-slate-500">{row.projects?.project_code ?? '—'}</span>
            if (col === 'unit')    return <span className="font-bold text-slate-800 font-mono">{row.unit_number}</span>
            if (col === 'house')   return <span className="text-slate-600 text-xs">{row.house_number ?? '—'}</span>
            if (col === 'brand')   { const b = SALE_LABELS[row.sale_type]; return <span className={`px-2 py-0.5 rounded-full text-xs font-bold ${b?.cls}`}>{b?.label}</span> }
            if (col === 'policy')  return <span className="text-slate-500 text-xs">{row.warranty_versions?.version_code ?? '—'}</span>
            if (col === 'owner')   return <span className="text-slate-700 text-xs">{row.owner_name ?? <span className="text-slate-300">—</span>}</span>
            if (col === 'contact')  return <span className="text-slate-500 text-xs">{row.owner_contact ?? '—'}</span>
            if (col === 'transfer') return <span className="text-slate-500 text-xs">{formatDate(row.transfer_date)}</span>
            if (col === 'date')     return <span className="text-slate-500 text-xs">{formatDate(row.move_in_date ?? row.lease_start_date)}</span>
            return null
          }}
        />
      </div>
      <Modal open={modal !== null} title={modal === 'add' ? 'เพิ่มยูนิต' : 'แก้ไขยูนิต'} onClose={() => setModal(null)} size="lg">
        <div className="space-y-4">
          {error && <div className="bg-red-50 border border-red-200 text-red-600 text-sm px-4 py-3 rounded-xl">{error}</div>}
          <div className="grid grid-cols-2 gap-4">
            <Field label="โครงการ" required><select className={inputCls} value={form.project_id} onChange={e => f('project_id', e.target.value)}><option value="">— เลือก —</option>{projects.map(p => <option key={p.id} value={p.id}>{p.project_code} – {p.name_th}</option>)}</select></Field>
            <Field label="Product" required><select className={inputCls} value={form.sale_type} onChange={e => f('sale_type', e.target.value)}><option value="sena">SENA</option><option value="livnex">LivNex</option><option value="rentnex">RentNex</option></select></Field>
          </div>
          <div className="grid grid-cols-3 gap-4">
            <Field label="เลขยูนิต" required><input className={inputCls + ' font-mono'} value={form.unit_number} onChange={e => f('unit_number', e.target.value)} /></Field>
            <Field label="บ้านเลขที่"><input className={inputCls} value={form.house_number} onChange={e => f('house_number', e.target.value)} /></Field>
            <Field label="Warranty Version" required><select className={inputCls} value={form.warranty_version_id} onChange={e => f('warranty_version_id', e.target.value)}><option value="">— เลือก —</option>{warrantyVersions.map(pv => <option key={pv.id} value={pv.id}>{pv.version_code}</option>)}</select></Field>
          </div>
          <div className="border-t border-slate-100 pt-4">
            <p className="text-xs font-semibold text-slate-400 uppercase mb-3">วันสำคัญ</p>
            <div className="grid grid-cols-2 gap-4">
              {st === 'sena'    && <Field label="วันโอนกรรมสิทธิ์"><input type="date" className={inputCls} value={form.transfer_date} onChange={e => f('transfer_date', e.target.value)} /></Field>}
              {st === 'livnex'  && <Field label="วันเข้าอยู่"><input type="date" className={inputCls} value={form.move_in_date} onChange={e => f('move_in_date', e.target.value)} /></Field>}
              {st === 'rentnex' && <><Field label="วันเริ่มสัญญาเช่า"><input type="date" className={inputCls} value={form.lease_start_date} onChange={e => f('lease_start_date', e.target.value)} /></Field><Field label="วันสิ้นสุดสัญญา"><input type="date" className={inputCls} value={form.lease_end_date} onChange={e => f('lease_end_date', e.target.value)} /></Field></>}
            </div>
          </div>
          <div className="grid grid-cols-2 gap-4">
            <Field label="ชื่อเจ้าของ/ผู้เช่า"><input className={inputCls} value={form.owner_name} onChange={e => f('owner_name', e.target.value)} /></Field>
            <Field label="เบอร์ติดต่อ"><input className={inputCls} value={form.owner_contact} onChange={e => f('owner_contact', e.target.value)} /></Field>
          </div>
          <div className="flex gap-3 justify-end pt-2 border-t border-slate-100">
            <button onClick={() => setModal(null)} className="px-5 py-2.5 text-sm font-semibold text-slate-600 bg-slate-100 hover:bg-slate-200 rounded-xl">ยกเลิก</button>
            <button onClick={handleSave} disabled={saving} className="px-5 py-2.5 text-sm font-semibold text-white bg-blue-600 hover:bg-blue-700 disabled:opacity-50 rounded-xl">{saving ? 'กำลังบันทึก...' : 'บันทึก'}</button>
          </div>
        </div>
      </Modal>
      <ConfirmDialog open={!!deleteTarget} title="ปิดการใช้งานยูนิต" message={`ปิดยูนิต "${deleteTarget?.unit_number}" ใช่หรือไม่?`} confirmLabel="ปิด" onConfirm={handleDelete} onCancel={() => setDeleteTarget(null)} danger />
    </>
  )
}

// ══════════════════════════════════════════════════════════════
// WARRANTY TYPES CRUD TAB
// ══════════════════════════════════════════════════════════════
function WarrantyTypesCrudTab({ scope }: { scope: 'unit' | 'common' }) {
  const scopeCol = scope === 'unit' ? 'in_unit' : 'in_common_area'
  const [data, setData] = useState<WarrantyType[]>([])
  const [loading, setLoading] = useState(true)
  const [modal, setModal] = useState<'add' | 'edit' | null>(null)
  const [editTarget, setEditTarget] = useState<WarrantyType | null>(null)
  const [deleteTarget, setDeleteTarget] = useState<WarrantyType | null>(null)
  const [form, setForm] = useState({ code: '', name_th: '', name_en: '', in_unit: scope === 'unit', in_common_area: scope === 'common', is_active: true })
  const [saving, setSaving] = useState(false)
  const [error, setError] = useState('')

  const load = useCallback(async () => {
    setLoading(true)
    const { data: d } = await supabase.from('warranty_types').select('*').eq(scopeCol, true).order('code')
    setData((d ?? []) as WarrantyType[])
    setLoading(false)
  }, [scopeCol])
  useEffect(() => { load() }, [load])

  function openAdd() {
    setForm({ code: '', name_th: '', name_en: '', in_unit: scope === 'unit', in_common_area: scope === 'common', is_active: true })
    setError(''); setEditTarget(null); setModal('add')
  }
  function openEdit(w: WarrantyType) {
    setEditTarget(w)
    setForm({ code: w.code, name_th: w.name_th, name_en: w.name_en ?? '', in_unit: w.in_unit, in_common_area: w.in_common_area, is_active: w.is_active })
    setError(''); setModal('edit')
  }
  async function handleSave() {
    if (!form.code.trim() || !form.name_th.trim()) { setError('กรุณากรอก Code และ ชื่อ'); return }
    setSaving(true); setError('')
    try {
      const payload = { code: form.code.trim().toUpperCase(), name_th: form.name_th.trim(), name_en: (form.name_en as string).trim() || null, in_unit: form.in_unit, in_common_area: form.in_common_area, is_active: form.is_active }
      if (modal === 'add') { const { error: e } = await supabase.from('warranty_types').insert(payload); if (e) throw e }
      else if (editTarget) { const { error: e } = await supabase.from('warranty_types').update({ ...payload, updated_at: new Date().toISOString() }).eq('id', editTarget.id); if (e) throw e }
      setModal(null); await load()
    } catch (e: unknown) { setError(e instanceof Error ? e.message : 'เกิดข้อผิดพลาด') }
    finally { setSaving(false) }
  }
  async function handleDelete() {
    if (!deleteTarget) return
    await supabase.from('warranty_types').update({ is_active: false, updated_at: new Date().toISOString() }).eq('id', deleteTarget.id)
    setDeleteTarget(null); await load()
  }
  const fwt = (k: string, v: unknown) => setForm(p => ({ ...p, [k]: v }))

  return (
    <>
      <div className="flex justify-end mb-4">
        <button onClick={openAdd} className="px-4 py-2 bg-blue-600 hover:bg-blue-700 text-white text-sm font-semibold rounded-xl">+ เพิ่มประเภทประกัน</button>
      </div>
      <div className="bg-white rounded-2xl border border-slate-200 shadow-sm overflow-hidden">
        <DataTable
          columns={[
            { key: 'code',    label: 'Code',      width: '160px' },
            { key: 'name_th', label: 'ชื่อ (ไทย)' },
            { key: 'name_en', label: 'ชื่อ (EN)',  width: '180px' },
            { key: 'status',  label: 'สถานะ',      width: '110px' },
          ]}
          data={data} loading={loading} onEdit={openEdit} onDelete={setDeleteTarget}
          renderCell={(row, ck) => {
            if (ck === 'code')    return <span className="font-mono text-xs font-bold text-violet-700 bg-violet-50 px-2 py-0.5 rounded-lg">{row.code}</span>
            if (ck === 'name_th') return <span className="font-semibold text-slate-800">{row.name_th}</span>
            if (ck === 'name_en') return <span className="text-slate-500 text-xs">{row.name_en ?? '—'}</span>
            if (ck === 'status')  return <span className={`inline-flex items-center gap-1.5 px-2.5 py-0.5 rounded-full text-xs font-semibold whitespace-nowrap ${row.is_active ? 'bg-emerald-50 text-emerald-700 border border-emerald-200' : 'bg-slate-100 text-slate-400 border border-slate-200'}`}><span className={`w-1.5 h-1.5 rounded-full ${row.is_active ? 'bg-emerald-500' : 'bg-slate-400'}`} />{row.is_active ? 'ใช้งาน' : 'ปิด'}</span>
            return null
          }}
        />
      </div>
      <Modal open={modal !== null} title={modal === 'add' ? 'เพิ่มประเภทประกัน' : 'แก้ไขประเภทประกัน'} onClose={() => setModal(null)}>
        <div className="space-y-4">
          {error && <div className="bg-red-50 border border-red-200 text-red-600 text-sm px-4 py-3 rounded-xl">{error}</div>}
          <Field label="Code" required><input className={inputCls + ' font-mono uppercase'} value={form.code} onChange={e => fwt('code', e.target.value)} disabled={modal === 'edit'} placeholder="เช่น STRUCTURE" /></Field>
          <Field label="ชื่อ (ไทย)" required><input className={inputCls} value={form.name_th} onChange={e => fwt('name_th', e.target.value)} /></Field>
          <Field label="ชื่อ (EN)"><input className={inputCls} value={form.name_en as string} onChange={e => fwt('name_en', e.target.value)} /></Field>
          <div className="grid grid-cols-2 gap-4">
            <Field label="ขอบเขต">
              <div className="space-y-2 pt-1">
                <label className="flex items-center gap-2 cursor-pointer"><input type="checkbox" checked={form.in_unit} onChange={e => fwt('in_unit', e.target.checked)} className="w-4 h-4 accent-blue-600" /><span className="text-sm">Unit / ยูนิต</span></label>
                <label className="flex items-center gap-2 cursor-pointer"><input type="checkbox" checked={form.in_common_area} onChange={e => fwt('in_common_area', e.target.checked)} className="w-4 h-4 accent-blue-600" /><span className="text-sm">Common Area</span></label>
              </div>
            </Field>
            <Field label="สถานะ">
              <div className="space-y-2 pt-1">
                <label className="flex items-center gap-2 cursor-pointer"><input type="radio" checked={form.is_active} onChange={() => fwt('is_active', true)} className="accent-blue-600" /><span className="text-sm">ใช้งาน</span></label>
                <label className="flex items-center gap-2 cursor-pointer"><input type="radio" checked={!form.is_active} onChange={() => fwt('is_active', false)} className="accent-slate-400" /><span className="text-sm text-slate-500">ปิด</span></label>
              </div>
            </Field>
          </div>
          <div className="flex gap-3 justify-end pt-2 border-t border-slate-100">
            <button onClick={() => setModal(null)} className="px-5 py-2.5 text-sm font-semibold text-slate-600 bg-slate-100 hover:bg-slate-200 rounded-xl">ยกเลิก</button>
            <button onClick={handleSave} disabled={saving} className="px-5 py-2.5 text-sm font-semibold text-white bg-blue-600 hover:bg-blue-700 disabled:opacity-50 rounded-xl">{saving ? 'กำลังบันทึก...' : 'บันทึก'}</button>
          </div>
        </div>
      </Modal>
      <ConfirmDialog open={!!deleteTarget} title="ปิดการใช้งาน" message={`ปิดประเภทประกัน "${deleteTarget?.name_th}" ใช่หรือไม่?`} confirmLabel="ปิด" onConfirm={handleDelete} onCancel={() => setDeleteTarget(null)} danger />
    </>
  )
}

// ══════════════════════════════════════════════════════════════
// REPAIR ITEMS CRUD TAB
// ══════════════════════════════════════════════════════════════
function RepairItemsCrudTab({ scope }: { scope: 'unit' | 'common' }) {
  const scopeCode = scope === 'unit' ? 'UNIT' : 'COMMON_AREA'
  const [data, setData] = useState<RepairItem[]>([])
  const [scopeId, setScopeId] = useState<string | null>(null)
  const [search, setSearch] = useState('')
  const [loading, setLoading] = useState(true)
  const [modal, setModal] = useState<'add' | 'edit' | null>(null)
  const [editTarget, setEditTarget] = useState<RepairItem | null>(null)
  const [deleteTarget, setDeleteTarget] = useState<RepairItem | null>(null)
  const [form, setForm] = useState({ name_th: '', is_active: true })
  const [saving, setSaving] = useState(false)
  const [error, setError] = useState('')

  const load = useCallback(async () => {
    setLoading(true)
    const { data: sc } = await supabase.from('asset_scopes').select('id').eq('name_en', scopeCode).single()
    const sid = sc?.id ?? null
    setScopeId(sid)
    if (!sid) { setData([]); setLoading(false); return }
    const { data: d } = await supabase.from('repair_items')
      .select('*')
      .eq('asset_scope_id', sid)
      .is('warranty_version_id', null)
      .order('name_th')
    setData((d ?? []) as unknown as RepairItem[])
    setLoading(false)
  }, [scopeCode])

  useEffect(() => { load() }, [load])

  const filtered = useMemo(() => search ? data.filter(d => d.name_th.includes(search)) : data, [data, search])

  function openAdd() {
    setForm({ name_th: '', is_active: true })
    setError(''); setEditTarget(null); setModal('add')
  }
  function openEdit(s: RepairItem) {
    setEditTarget(s)
    setForm({ name_th: s.name_th, is_active: s.is_active })
    setError(''); setModal('edit')
  }
  async function handleSave() {
    if (!form.name_th.trim()) { setError('กรุณากรอกชื่อรายการซ่อม'); return }
    if (!scopeId) { setError('ไม่พบขอบเขต'); return }
    setSaving(true); setError('')
    try {
      if (modal === 'add') {
        const { error: e } = await supabase.from('repair_items').insert({
          name_th: form.name_th.trim(), is_active: form.is_active, asset_scope_id: scopeId,
        })
        if (e) throw e
      } else if (editTarget) {
        const { error: e } = await supabase.from('repair_items').update({
          name_th: form.name_th.trim(), is_active: form.is_active, updated_at: new Date().toISOString(),
        }).eq('id', editTarget.id)
        if (e) throw e
      }
      setModal(null); await load()
    } catch (e: unknown) { setError(e instanceof Error ? e.message : 'เกิดข้อผิดพลาด') }
    finally { setSaving(false) }
  }
  async function handleDelete() {
    if (!deleteTarget) return
    await supabase.from('repair_items').update({ is_active: false, updated_at: new Date().toISOString() }).eq('id', deleteTarget.id)
    setDeleteTarget(null); await load()
  }
  const f = (k: string, v: unknown) => setForm(p => ({ ...p, [k]: v }))

  return (
    <>
      <div className="flex items-center gap-3 mb-4 flex-wrap">
        <input type="text" placeholder="ค้นหา..." value={search} onChange={e => setSearch(e.target.value)} className="border border-slate-200 rounded-xl px-4 py-2 text-sm focus:outline-none focus:ring-2 focus:ring-blue-500 w-60" />
        <button onClick={openAdd} className="ml-auto px-4 py-2 bg-blue-600 hover:bg-blue-700 text-white text-sm font-semibold rounded-xl">+ เพิ่มรายการซ่อม</button>
      </div>
      <div className="bg-blue-50 border border-blue-200 rounded-xl px-4 py-3 text-xs text-blue-700 mb-4">
        รายการซ่อมในหน้านี้เป็น <strong>master data</strong> — ใช้ผูกกับประเภทประกันภายใน Warranty Version
      </div>
      <div className="bg-white rounded-2xl border border-slate-200 shadow-sm overflow-hidden">
        <DataTable
          columns={[
            { key: 'name_th', label: 'รายการซ่อม' },
            { key: 'status',  label: 'สถานะ', width: '90px' },
          ]}
          data={filtered} loading={loading} onEdit={openEdit} onDelete={setDeleteTarget}
          renderCell={(row, ck) => {
            if (ck === 'name_th') return <span className="font-semibold text-slate-800">{row.name_th}</span>
            if (ck === 'status') return <span className={`inline-flex items-center gap-1.5 px-2.5 py-0.5 rounded-full text-xs font-semibold whitespace-nowrap ${row.is_active ? 'bg-emerald-50 text-emerald-700 border border-emerald-200' : 'bg-slate-100 text-slate-400 border border-slate-200'}`}><span className={`w-1.5 h-1.5 rounded-full ${row.is_active ? 'bg-emerald-500' : 'bg-slate-400'}`} />{row.is_active ? 'ใช้งาน' : 'ปิด'}</span>
            return null
          }}
        />
      </div>
      <Modal open={modal !== null} title={modal === 'add' ? 'เพิ่มรายการซ่อม' : 'แก้ไขรายการซ่อม'} onClose={() => setModal(null)}>
        <div className="space-y-4">
          {error && <div className="bg-red-50 border border-red-200 text-red-600 text-sm px-4 py-3 rounded-xl">{error}</div>}
          <Field label="ชื่อรายการซ่อม (ไทย)" required><input className={inputCls} value={form.name_th} onChange={e => f('name_th', e.target.value)} /></Field>
          <Field label="สถานะ">
            <div className="flex gap-3 pt-2">
              <label className="flex items-center gap-2 cursor-pointer"><input type="radio" checked={form.is_active} onChange={() => f('is_active', true)} className="accent-blue-600" /><span className="text-sm">ใช้งาน</span></label>
              <label className="flex items-center gap-2 cursor-pointer"><input type="radio" checked={!form.is_active} onChange={() => f('is_active', false)} className="accent-slate-400" /><span className="text-sm text-slate-500">ปิด</span></label>
            </div>
          </Field>
          <div className="flex gap-3 justify-end pt-2 border-t border-slate-100">
            <button onClick={() => setModal(null)} className="px-5 py-2.5 text-sm font-semibold text-slate-600 bg-slate-100 hover:bg-slate-200 rounded-xl">ยกเลิก</button>
            <button onClick={handleSave} disabled={saving} className="px-5 py-2.5 text-sm font-semibold text-white bg-blue-600 hover:bg-blue-700 disabled:opacity-50 rounded-xl">{saving ? 'กำลังบันทึก...' : 'บันทึก'}</button>
          </div>
        </div>
      </Modal>
      <ConfirmDialog open={!!deleteTarget} title="ปิดการใช้งาน" message={`ปิดรายการซ่อม "${deleteTarget?.name_th}" ใช่หรือไม่?`} confirmLabel="ปิด" onConfirm={handleDelete} onCancel={() => setDeleteTarget(null)} danger />
    </>
  )
}

// ══════════════════════════════════════════════════════════════
// POLICY VERSIONS CRUD TAB
// ══════════════════════════════════════════════════════════════
function WarrantyVersionsCrudTab() {
  interface PVRow extends WarrantyVersion {
    product_id: string | null
    property_type_id: string | null
    asset_scope_id: string | null
    product?: { name_th: string; name_en: string | null } | null
    property_types?: { name_th: string } | null
    asset_scopes?: { name_en: string; name_th: string } | null
  }
  const [data, setData] = useState<PVRow[]>([])
  const [products, setProducts] = useState<Product[]>([])
  const [propTypes, setPropTypes] = useState<PropertyType[]>([])
  const [assetScopes, setAssetScopes] = useState<{ id: string; name_en: string; name_th: string }[]>([])
  const [loading, setLoading] = useState(true)
  const [modal, setModal] = useState<'add' | 'edit' | null>(null)
  const [editTarget, setEditTarget] = useState<PVRow | null>(null)
  const [deleteTarget, setDeleteTarget] = useState<PVRow | null>(null)
  const EMPTY_PV = { version_code: '', name: '', description: '', product_id: '', property_type_id: '', asset_scope_id: '', effective_date: '', status: 'active' }
  const [form, setForm] = useState(EMPTY_PV)
  const [saving, setSaving] = useState(false)
  const [error, setError] = useState('')
  const [fScope, setFScope] = useState('')
  const [fProduct, setFProduct] = useState('')
  const [fPropType, setFPropType] = useState('')
  const [fStatus, setFStatus] = useState('')
  const [fSearch, setFSearch] = useState('')

  const load = useCallback(async () => {
    setLoading(true)
    const { data: d } = await supabase.from('warranty_versions')
      .select('*, product:product(name_th, name_en), property_types(name_th), asset_scopes(name_en, name_th)')
      .order('version_code')
    setData((d ?? []) as unknown as PVRow[])
    setLoading(false)
  }, [])

  useEffect(() => {
    load()
    supabase.from('product').select('id, name_th, name_en, is_active').eq('is_active', true).then(({ data }) => setProducts((data ?? []) as Product[]))
    supabase.from('property_types').select('id, name_th').then(({ data }) => setPropTypes((data ?? []) as PropertyType[]))
    supabase.from('asset_scopes').select('id, name_en, name_th').then(({ data }) => setAssetScopes((data ?? []) as { id: string; name_en: string; name_th: string }[]))
  }, [load])

  function openAdd() { setForm(EMPTY_PV); setError(''); setEditTarget(null); setModal('add') }
  function openEdit(v: PVRow) {
    setEditTarget(v)
    setForm({ version_code: v.version_code, name: v.name ?? '', description: v.description ?? '', product_id: v.product_id ?? '', property_type_id: v.property_type_id ?? '', asset_scope_id: v.asset_scope_id ?? '', effective_date: v.effective_date ?? '', status: v.status ?? 'active' })
    setError(''); setModal('edit')
  }

  // ── Config panel ─────────────────────────────────────────────────────────
  const [configTarget, setConfigTarget] = useState<PVRow | null>(null)

  function openConfig(v: PVRow) { setConfigTarget(v) }
  async function handleSave() {
    if (!form.version_code.trim() || !form.name.trim()) { setError('กรุณากรอก Version Code และ ชื่อ'); return }
    if (!form.asset_scope_id) { setError('กรุณาเลือกขอบเขต (UNIT หรือ COMMON_AREA)'); return }
    const newCode = form.version_code.trim().toUpperCase()
    const newName = form.name.trim()
    const dupCode = data.find(v => v.version_code.toUpperCase() === newCode && v.id !== editTarget?.id)
    if (dupCode) { setError(`Version Code "${newCode}" ซ้ำกับที่มีอยู่แล้ว`); return }
    const dupName = data.find(v => (v.name ?? '').trim() === newName && v.id !== editTarget?.id)
    if (dupName) { setError(`ชื่อ "${newName}" ซ้ำกับที่มีอยู่แล้ว`); return }
    setSaving(true); setError('')
    try {
      const payload = { version_code: newCode, name: newName, description: form.description.trim() || null, product_id: form.product_id || null, property_type_id: form.property_type_id || null, asset_scope_id: form.asset_scope_id, effective_date: form.effective_date || null, status: form.status }
      if (modal === 'add') { const { error: e } = await supabase.from('warranty_versions').insert(payload); if (e) throw e }
      else if (editTarget) { const { error: e } = await supabase.from('warranty_versions').update({ ...payload, updated_at: new Date().toISOString() }).eq('id', editTarget.id); if (e) throw e }
      setModal(null); await load()
    } catch (e: unknown) { setError(e instanceof Error ? e.message : 'เกิดข้อผิดพลาด') }
    finally { setSaving(false) }
  }

  async function handleDuplicate(src: PVRow) {
    setError('')
    // หา version_code ใหม่ที่ไม่ซ้ำ (ต่อท้าย _COPY, _COPY2, …)
    const existingCodes = new Set(data.map(v => v.version_code.toUpperCase()))
    let newCode = `${src.version_code}_COPY`
    let i = 2
    while (existingCodes.has(newCode.toUpperCase())) { newCode = `${src.version_code}_COPY${i++}` }
    // หา name ใหม่ที่ไม่ซ้ำ
    const existingNames = new Set(data.map(v => (v.name ?? '').trim()))
    const baseName = `สำเนาของ ${src.name ?? src.version_code}`
    let newName = baseName
    let j = 2
    while (existingNames.has(newName)) { newName = `${baseName} (${j++})` }

    try {
      // 1) สร้าง PV ใหม่ (draft)
      const { data: ins, error: e1 } = await supabase.from('warranty_versions').insert({
        version_code: newCode, name: newName, description: src.description ?? null,
        product_id: src.product_id ?? null, property_type_id: src.property_type_id ?? null,
        asset_scope_id: src.asset_scope_id, effective_date: src.effective_date ?? null,
        status: 'draft',
      }).select('id').single()
      if (e1 || !ins) throw e1 ?? new Error('insert failed')
      const newPvId = ins.id

      // 2) คัดลอก rules
      const { data: rules } = await supabase.from('warranty_policy_rules')
        .select('warranty_type_id, duration_value, duration_unit, base_date_type_id, asset_scope_id, property_type_id, is_active')
        .eq('warranty_version_id', src.id)
      if (rules && rules.length > 0) {
        const ruleRows = rules.map(r => ({ ...r, warranty_version_id: newPvId }))
        const { error: e2 } = await supabase.from('warranty_policy_rules').insert(ruleRows)
        if (e2) throw e2
      }

      // 3) คัดลอก repair_items
      const { data: items } = await supabase.from('repair_items')
        .select('name_th, asset_scope_id, warranty_type_id, is_active')
        .eq('warranty_version_id', src.id)
      if (items && items.length > 0) {
        const itemRows = items.map(r => ({ ...r, warranty_version_id: newPvId }))
        const { error: e3 } = await supabase.from('repair_items').insert(itemRows)
        if (e3) throw e3
      }

      await load()
    } catch (e: unknown) {
      alert(`Duplicate ล้มเหลว: ${e instanceof Error ? e.message : 'unknown'}`)
    }
  }

  async function handleDeletePV() {
    if (!deleteTarget) return
    await supabase.from('warranty_versions').update({ status: 'archived', updated_at: new Date().toISOString() }).eq('id', deleteTarget.id)
    setDeleteTarget(null); await load()
  }
  const fpv = (k: string, v: string) => setForm(p => ({ ...p, [k]: v }))
  const STATUS_CLS: Record<string, string> = { active: 'bg-emerald-50 text-emerald-700 border border-emerald-200', draft: 'bg-yellow-50 text-yellow-700 border border-yellow-200', archived: 'bg-slate-100 text-slate-400 border border-slate-200' }

  if (configTarget) {
    return <PolicyRulesPanel version={configTarget} onBack={() => setConfigTarget(null)} assetScopeId={configTarget.asset_scope_id} />
  }

  const filteredData = data.filter(v => {
    if (fScope && v.asset_scope_id !== fScope) return false
    if (fProduct && (v.product_id ?? '') !== fProduct) return false
    if (fPropType && (v.property_type_id ?? '') !== fPropType) return false
    if (fStatus && v.status !== fStatus) return false
    if (fSearch) {
      const s = fSearch.toLowerCase()
      if (!v.version_code.toLowerCase().includes(s) && !(v.name ?? '').toLowerCase().includes(s)) return false
    }
    return true
  })

  return (
    <>
      <div className="flex flex-wrap gap-3 items-center mb-4">
        <input
          type="text"
          value={fSearch}
          onChange={e => setFSearch(e.target.value)}
          placeholder="🔍  ค้นหา code / ชื่อ"
          className="border border-slate-200 rounded-xl px-3.5 py-2 text-sm focus:outline-none focus:ring-2 focus:ring-blue-500 min-w-[200px]"
        />
        <select className="border border-slate-200 rounded-xl px-3 py-2 text-sm focus:outline-none focus:ring-2 focus:ring-blue-500" value={fScope} onChange={e => setFScope(e.target.value)}>
          <option value="">ทุกขอบเขต</option>
          {assetScopes.map(sc => <option key={sc.id} value={sc.id}>{sc.name_en}</option>)}
        </select>
        <select className="border border-slate-200 rounded-xl px-3 py-2 text-sm focus:outline-none focus:ring-2 focus:ring-blue-500" value={fProduct} onChange={e => setFProduct(e.target.value)}>
          <option value="">ทุก Product</option>
          {products.map(p => <option key={p.id} value={p.id}>{p.name_en}</option>)}
        </select>
        <select className="border border-slate-200 rounded-xl px-3 py-2 text-sm focus:outline-none focus:ring-2 focus:ring-blue-500" value={fPropType} onChange={e => setFPropType(e.target.value)}>
          <option value="">ทุกประเภทอสังหา</option>
          {propTypes.map(p => <option key={p.id} value={p.id}>{p.name_th}</option>)}
        </select>
        <select className="border border-slate-200 rounded-xl px-3 py-2 text-sm focus:outline-none focus:ring-2 focus:ring-blue-500" value={fStatus} onChange={e => setFStatus(e.target.value)}>
          <option value="">ทุกสถานะ</option>
          <option value="active">Active</option>
          <option value="draft">Draft</option>
          <option value="archived">Archived</option>
        </select>
        {(fScope || fProduct || fPropType || fStatus || fSearch) && (
          <button
            onClick={() => { setFScope(''); setFProduct(''); setFPropType(''); setFStatus(''); setFSearch('') }}
            className="text-xs text-slate-500 hover:text-slate-700 underline"
          >ล้าง filter</button>
        )}
        <button onClick={openAdd} className="ml-auto px-4 py-2 bg-blue-600 hover:bg-blue-700 text-white text-sm font-semibold rounded-xl">+ เพิ่ม Warranty Version</button>
      </div>
      <div className="bg-white rounded-2xl border border-slate-200 shadow-sm overflow-hidden">
        <DataTable
          columns={[
            { key: 'version_code', label: 'Version Code', width: '180px' },
            { key: 'name',         label: 'ชื่อ' },
            { key: 'scope',        label: 'ขอบเขต',       width: '110px' },
            { key: 'product',      label: 'Product',      width: '110px' },
            { key: 'proptype',     label: 'ประเภทอสังหา', width: '120px' },
            { key: 'eff_date',     label: 'วันที่มีผล',  width: '110px' },
            { key: 'status',       label: 'สถานะ',        width: '90px' },
            { key: 'config',       label: 'ประกัน',       width: '80px' },
            { key: 'duplicate',    label: '',             width: '90px' },
          ]}
          data={filteredData} loading={loading} onEdit={openEdit} onDelete={setDeleteTarget}
          renderCell={(row, ck) => {
            const pv = row as unknown as PVRow
            if (ck === 'version_code') return <span className="font-mono text-xs font-bold text-blue-700 bg-blue-50 px-2 py-0.5 rounded-md">{row.version_code}</span>
            if (ck === 'name')         return <span className="font-semibold text-slate-800 text-sm">{pv.name ?? '—'}</span>
            if (ck === 'scope')        return pv.asset_scopes ? <span className="inline-flex items-center px-2 py-0.5 rounded-md text-xs font-mono font-semibold bg-indigo-50 text-indigo-700 border border-indigo-200">{pv.asset_scopes.name_en}</span> : <span className="text-slate-300 text-xs">—</span>
            if (ck === 'product')      return <span className="text-xs text-slate-600">{pv.product?.name_en ?? <span className="text-slate-300">—</span>}</span>
            if (ck === 'proptype')     return <span className="text-xs text-slate-600">{pv.property_types?.name_th ?? <span className="text-slate-300">—</span>}</span>
            if (ck === 'eff_date')     return <span className="text-xs text-slate-500">{formatDate(pv.effective_date)}</span>
            if (ck === 'status')       return <span className={`inline-flex items-center px-2.5 py-0.5 rounded-full text-xs font-semibold whitespace-nowrap ${STATUS_CLS[pv.status ?? ''] ?? 'bg-slate-100 text-slate-400 border border-slate-200'}`}>{pv.status ?? '—'}</span>
            if (ck === 'config')       return <button onClick={() => openConfig(pv)} className="px-2.5 py-1 text-xs font-semibold text-indigo-600 hover:bg-indigo-50 rounded-lg transition-colors">⚙ Config</button>
            if (ck === 'duplicate')    return <button onClick={() => handleDuplicate(pv)} className="px-2.5 py-1 text-xs font-semibold text-slate-600 hover:bg-slate-100 rounded-lg transition-colors" title="Duplicate (สร้างสำเนาเป็น draft)">⧉ Duplicate</button>
            return null
          }}
        />
      </div>
      <Modal open={modal !== null} title={modal === 'add' ? 'เพิ่ม Warranty Version' : 'แก้ไข Warranty Version'} onClose={() => setModal(null)}>
        <div className="space-y-4">
          {error && <div className="bg-red-50 border border-red-200 text-red-600 text-sm px-4 py-3 rounded-xl">{error}</div>}
          <div className="grid grid-cols-2 gap-4">
            <Field label="Version Code" required>
              <input className={inputCls + ' font-mono uppercase'} value={form.version_code} onChange={e => fpv('version_code', e.target.value)} disabled={modal === 'edit'} placeholder="เช่น SENA_CONDO_V2" />
            </Field>
            <Field label="สถานะ">
              <select className={inputCls} value={form.status} onChange={e => fpv('status', e.target.value)}>
                <option value="active">Active</option>
                <option value="draft">Draft</option>
                <option value="archived">Archived</option>
              </select>
            </Field>
          </div>
          <Field label="ชื่อ Version" required><input className={inputCls} value={form.name} onChange={e => fpv('name', e.target.value)} /></Field>
          <Field label="ขอบเขต" required>
            <select className={inputCls} value={form.asset_scope_id} onChange={e => fpv('asset_scope_id', e.target.value)}>
              <option value="">— เลือกขอบเขต —</option>
              {assetScopes.map(sc => <option key={sc.id} value={sc.id}>{sc.name_en} — {sc.name_th}</option>)}
            </select>
          </Field>
          <div className="grid grid-cols-2 gap-4">
            <Field label="Product">
              <select className={inputCls} value={form.product_id} onChange={e => fpv('product_id', e.target.value)}>
                <option value="">— ทุก Product —</option>
                {products.map(p => <option key={p.id} value={p.id}>{p.name_en} ({p.name_th})</option>)}
              </select>
            </Field>
            <Field label="ประเภทอสังหา">
              <select className={inputCls} value={form.property_type_id} onChange={e => fpv('property_type_id', e.target.value)}>
                <option value="">— ทุกประเภท —</option>
                {propTypes.map(p => <option key={p.id} value={p.id}>{p.name_th}</option>)}
              </select>
            </Field>
          </div>
          <Field label="วันที่มีผล (Effective Date)"><input type="date" className={inputCls} value={form.effective_date} onChange={e => fpv('effective_date', e.target.value)} /></Field>
          <Field label="คำอธิบาย"><textarea rows={2} className={inputCls + ' resize-none'} value={form.description} onChange={e => fpv('description', e.target.value)} /></Field>
          <div className="flex gap-3 justify-end pt-2 border-t border-slate-100">
            <button onClick={() => setModal(null)} className="px-5 py-2.5 text-sm font-semibold text-slate-600 bg-slate-100 hover:bg-slate-200 rounded-xl">ยกเลิก</button>
            <button onClick={handleSave} disabled={saving} className="px-5 py-2.5 text-sm font-semibold text-white bg-blue-600 hover:bg-blue-700 disabled:opacity-50 rounded-xl">{saving ? 'กำลังบันทึก...' : 'บันทึก'}</button>
          </div>
        </div>
      </Modal>
      <ConfirmDialog open={!!deleteTarget} title="Archive Version" message={`Archive "${deleteTarget?.version_code}" ใช่หรือไม่? สถานะจะเปลี่ยนเป็น archived`} confirmLabel="Archive" onConfirm={handleDeletePV} onCancel={() => setDeleteTarget(null)} danger />
    </>
  )
}

// ══════════════════════════════════════════════════════════════
// POLICY RULES PANEL (sub-view of WarrantyVersionsCrudTab)
// ══════════════════════════════════════════════════════════════
interface PolicyRule {
  id: string
  warranty_version_id: string
  warranty_type_id: string
  duration_value: number | null
  duration_unit: string | null
  base_date_type_id: string | null
  is_active: boolean
  warranty_types?: { code: string; name_th: string } | null
  base_date_types?: { name_th: string } | null
}

function PolicyRulesPanel({ version, onBack, assetScopeId }: {
  version: { id: string; version_code: string; name?: string | null }
  onBack: () => void
  assetScopeId: string | null
}) {
  const [rules, setRules]       = useState<PolicyRule[]>([])
  const [loading, setLoading]   = useState(true)
  const [wTypes, setWTypes]     = useState<WarrantyType[]>([])
  const [bdTypes, setBdTypes]   = useState<BaseDateType[]>([])
  const [modal, setModal]       = useState<'add' | 'edit' | null>(null)
  const [editTarget, setEditTarget] = useState<PolicyRule | null>(null)
  const [deleteTarget, setDeleteTarget] = useState<PolicyRule | null>(null)
  const EMPTY = { warranty_type_id: '', duration_value: 1, duration_unit: 'year', base_date_type_id: '', is_active: true }
  const [form, setForm]         = useState(EMPTY)
  const [saving, setSaving]     = useState(false)
  const [error, setError]       = useState('')

  const load = useCallback(async () => {
    setLoading(true)
    const { data: d } = await supabase
      .from('warranty_policy_rules')
      .select('*, warranty_types(code, name_th), base_date_types(name_th)')
      .eq('warranty_version_id', version.id)
      .eq('is_active', true)
      .order('created_at')
    setRules((d ?? []) as unknown as PolicyRule[])
    setLoading(false)
  }, [version.id])

  useEffect(() => {
    load()
    supabase.from('warranty_types').select('id, code, name_th').eq('is_active', true).order('code')
      .then(({ data }) => setWTypes((data ?? []) as WarrantyType[]))
    supabase.from('base_date_types').select('id, name_en, name_th').order('name_th')
      .then(({ data }) => setBdTypes((data ?? []) as BaseDateType[]))
  }, [load])

  function openAdd() { setForm(EMPTY); setError(''); setEditTarget(null); setModal('add') }
  function openEdit(r: PolicyRule) {
    setEditTarget(r)
    setForm({ warranty_type_id: r.warranty_type_id, duration_value: r.duration_value ?? 1, duration_unit: r.duration_unit ?? 'year', base_date_type_id: r.base_date_type_id ?? '', is_active: r.is_active })
    setError(''); setModal('edit')
  }
  async function handleSave() {
    if (!form.warranty_type_id) { setError('กรุณาเลือกประเภทประกัน'); return }
    setSaving(true); setError('')
    try {
      const payload = { warranty_version_id: version.id, warranty_type_id: form.warranty_type_id, duration_value: form.duration_value, duration_unit: form.duration_unit, base_date_type_id: form.base_date_type_id || null, is_active: form.is_active }
      if (modal === 'add') { const { error: e } = await supabase.from('warranty_policy_rules').insert(payload); if (e) throw e }
      else if (editTarget) { const { error: e } = await supabase.from('warranty_policy_rules').update({ ...payload, updated_at: new Date().toISOString() }).eq('id', editTarget.id); if (e) throw e }
      setModal(null); await load()
    } catch (e: unknown) { setError(e instanceof Error ? e.message : 'เกิดข้อผิดพลาด') }
    finally { setSaving(false) }
  }
  async function handleDelete() {
    if (!deleteTarget) return
    await supabase.from('warranty_policy_rules').update({ is_active: false, updated_at: new Date().toISOString() }).eq('id', deleteTarget.id)
    setDeleteTarget(null); await load()
  }
  const UNIT_LABELS: Record<string, string> = { year: 'ปี', month: 'เดือน', day: 'วัน' }

  return (
    <>
      <div className="flex items-center gap-3 mb-5">
        <button onClick={onBack} className="flex items-center gap-1.5 text-sm text-slate-500 hover:text-slate-800 font-medium transition-colors">
          <svg className="w-4 h-4" fill="none" viewBox="0 0 24 24" stroke="currentColor" strokeWidth={2}><path strokeLinecap="round" strokeLinejoin="round" d="M15 19l-7-7 7-7" /></svg>
          กลับ Warranty Version
        </button>
        <span className="text-slate-300">/</span>
        <span className="font-semibold text-slate-800 text-sm">⚙ Config: <span className="font-mono text-blue-700">{version.version_code}</span></span>
        {version.name && <span className="text-slate-400 text-sm">— {version.name}</span>}
      </div>

      <div className="bg-blue-50 border border-blue-200 rounded-xl px-4 py-3 text-xs text-blue-700 mb-4">
        กำหนดประเภทประกัน ระยะเวลา และวันเริ่มนับ สำหรับ Warranty Version นี้
      </div>

      <div className="flex justify-end mb-4">
        <button onClick={openAdd} className="px-4 py-2 bg-blue-600 hover:bg-blue-700 text-white text-sm font-semibold rounded-xl">+ เพิ่มรายการประกัน</button>
      </div>

      <div className="space-y-3">
        {loading && <div className="text-center text-slate-400 py-8">กำลังโหลด...</div>}
        {!loading && rules.length === 0 && <div className="text-center text-slate-400 py-8 bg-white rounded-2xl border border-slate-200">ยังไม่มีประเภทประกันใน Warranty Version นี้</div>}
        {rules.map(r => (
          <PolicyRuleCard
            key={r.id}
            rule={r}
            warrantyVersionId={version.id}
            assetScopeId={assetScopeId}
            unitLabel={UNIT_LABELS[r.duration_unit ?? ''] ?? r.duration_unit ?? ''}
            onEdit={() => openEdit(r)}
            onDelete={() => setDeleteTarget(r)}
          />
        ))}
        <div className="text-xs text-slate-400 px-1">{rules.length} รายการ</div>
      </div>

      <Modal open={modal !== null} title={modal === 'add' ? 'เพิ่มรายการประกัน' : 'แก้ไขรายการประกัน'} onClose={() => setModal(null)}>
        <div className="space-y-4">
          {error && <div className="bg-red-50 border border-red-200 text-red-600 text-sm px-4 py-3 rounded-xl">{error}</div>}
          <Field label="ประเภทประกัน" required>
            <select className={inputCls} value={form.warranty_type_id} onChange={e => setForm(p => ({ ...p, warranty_type_id: e.target.value }))}>
              <option value="">— เลือก —</option>
              {wTypes.map(w => <option key={w.id} value={w.id}>{w.name_th} ({w.code})</option>)}
            </select>
          </Field>
          <div className="grid grid-cols-2 gap-4">
            <Field label="ระยะเวลา" required>
              <input type="number" min={1} className={inputCls} value={form.duration_value} onChange={e => setForm(p => ({ ...p, duration_value: +e.target.value }))} />
            </Field>
            <Field label="หน่วย">
              <select className={inputCls} value={form.duration_unit} onChange={e => setForm(p => ({ ...p, duration_unit: e.target.value }))}>
                <option value="year">ปี</option>
                <option value="month">เดือน</option>
                <option value="day">วัน</option>
              </select>
            </Field>
          </div>
          <Field label="วันเริ่มนับ">
            <select className={inputCls} value={form.base_date_type_id} onChange={e => setForm(p => ({ ...p, base_date_type_id: e.target.value }))}>
              <option value="">— ไม่ระบุ —</option>
              {bdTypes.map(b => <option key={b.id} value={b.id}>{b.name_th}</option>)}
            </select>
          </Field>
          <div className="flex gap-3 justify-end pt-2 border-t border-slate-100">
            <button onClick={() => setModal(null)} className="px-5 py-2.5 text-sm font-semibold text-slate-600 bg-slate-100 hover:bg-slate-200 rounded-xl">ยกเลิก</button>
            <button onClick={handleSave} disabled={saving} className="px-5 py-2.5 text-sm font-semibold text-white bg-blue-600 hover:bg-blue-700 disabled:opacity-50 rounded-xl">{saving ? 'กำลังบันทึก...' : 'บันทึก'}</button>
          </div>
        </div>
      </Modal>
      <ConfirmDialog open={!!deleteTarget} title="ลบรายการ" message={`ลบ "${deleteTarget?.warranty_types?.name_th}" ออกจาก Warranty Version นี้ ใช่หรือไม่?`} confirmLabel="ลบ" onConfirm={handleDelete} onCancel={() => setDeleteTarget(null)} danger />
    </>
  )
}

// ── Policy Rule Card: ประเภทประกัน 1 รายการ + accordion รายการซ่อม ──
function PolicyRuleCard({ rule, warrantyVersionId, assetScopeId, unitLabel, onEdit, onDelete }: {
  rule: PolicyRule
  warrantyVersionId: string
  assetScopeId: string | null
  unitLabel: string
  onEdit: () => void
  onDelete: () => void
}) {
  const [open, setOpen] = useState(false)
  const [items, setItems] = useState<RepairItem[]>([])
  const [masterItems, setMasterItems] = useState<RepairItem[]>([])
  const [itemsLoading, setItemsLoading] = useState(false)
  const [newItemId, setNewItemId] = useState('')
  const [adding, setAdding] = useState(false)
  const [itemError, setItemError] = useState('')
  const [deleteItem, setDeleteItem] = useState<RepairItem | null>(null)

  const loadItems = useCallback(async () => {
    setItemsLoading(true)
    const { data } = await supabase
      .from('repair_items')
      .select('*')
      .eq('warranty_version_id', warrantyVersionId)
      .eq('warranty_type_id', rule.warranty_type_id)
      .eq('is_active', true)
      .order('name_th')
    setItems((data ?? []) as unknown as RepairItem[])
    setItemsLoading(false)
  }, [warrantyVersionId, rule.warranty_type_id])

  useEffect(() => {
    if (open) {
      loadItems()
      // eslint-disable-next-line @typescript-eslint/no-explicit-any
      let mq: any = supabase.from('repair_items').select('id, name_th').eq('is_active', true).is('warranty_version_id', null).order('name_th')
      if (assetScopeId) mq = mq.eq('asset_scope_id', assetScopeId)
      mq.then(({ data }: { data: unknown }) => setMasterItems((data ?? []) as unknown as RepairItem[]))
    }
  }, [open, loadItems])

  async function handleAddItem() {
    if (!newItemId) { setItemError('กรุณาเลือกรายการซ่อม'); return }
    setAdding(true); setItemError('')
    try {
      const master = masterItems.find(m => m.id === newItemId)
      if (!master) throw new Error('ไม่พบรายการซ่อม')
      const payload = {
        name_th: master.name_th,
        warranty_version_id: warrantyVersionId,
        warranty_type_id: rule.warranty_type_id,
        asset_scope_id: assetScopeId,
        is_active: true,
      }
      const { error } = await supabase.from('repair_items').insert(payload)
      if (error) throw error
      setNewItemId('')
      await loadItems()
    } catch (e: unknown) {
      setItemError(e instanceof Error ? e.message : 'เกิดข้อผิดพลาด')
    } finally { setAdding(false) }
  }

  async function handleRemoveItem() {
    if (!deleteItem) return
    await supabase.from('repair_items').update({ is_active: false, updated_at: new Date().toISOString() }).eq('id', deleteItem.id)
    setDeleteItem(null)
    await loadItems()
  }

  const usedNames = new Set(items.map(i => i.name_th))
  const availableMaster = masterItems.filter(m => !usedNames.has(m.name_th))

  return (
    <div className="bg-white rounded-2xl border border-slate-200 shadow-sm overflow-hidden">
      <div className="flex items-center gap-3 px-4 py-3">
        <button onClick={() => setOpen(o => !o)} className="text-slate-400 hover:text-slate-700 transition-transform" style={{ transform: open ? 'rotate(90deg)' : 'rotate(0deg)' }}>
          <svg className="w-4 h-4" fill="none" stroke="currentColor" strokeWidth={2.5} viewBox="0 0 24 24"><path strokeLinecap="round" strokeLinejoin="round" d="M9 5l7 7-7 7" /></svg>
        </button>
        <div className="flex-1 flex items-center gap-3 flex-wrap">
          <span className="font-semibold text-slate-800 text-sm">{rule.warranty_types?.name_th ?? '—'}</span>
          <span className="font-mono text-[10px] text-slate-400">{rule.warranty_types?.code}</span>
          <span className="font-mono text-sm font-bold text-indigo-700">{rule.duration_value} {unitLabel}</span>
          {rule.base_date_types?.name_th && <span className="text-xs text-slate-500">· {rule.base_date_types.name_th}</span>}
        </div>
        <button onClick={onEdit} className="px-3 py-1 text-xs font-semibold text-slate-600 bg-slate-100 hover:bg-slate-200 rounded-lg">แก้ไข</button>
        <button onClick={onDelete} className="px-3 py-1 text-xs font-semibold text-red-600 bg-red-50 hover:bg-red-100 rounded-lg">ลบ</button>
      </div>

      {open && (
        <div className="border-t border-slate-100 bg-slate-50/50 px-4 py-3">
          <div className="text-xs font-semibold text-slate-500 uppercase tracking-wider mb-2">รายการซ่อม</div>

          {itemError && <div className="bg-red-50 border border-red-200 text-red-600 text-xs px-3 py-2 rounded-lg mb-2">{itemError}</div>}

          <div className="flex gap-2 mb-3">
            <select value={newItemId} onChange={e => setNewItemId(e.target.value)} className="flex-1 border border-slate-200 rounded-lg px-3 py-2 text-sm bg-white focus:outline-none focus:ring-2 focus:ring-blue-500">
              <option value="">— เลือกรายการซ่อมจาก master —</option>
              {availableMaster.map(m => <option key={m.id} value={m.id}>{m.name_th}</option>)}
            </select>
            <button onClick={handleAddItem} disabled={adding || !newItemId} className="px-4 py-2 text-sm font-semibold text-white bg-blue-600 hover:bg-blue-700 disabled:opacity-50 rounded-lg whitespace-nowrap">
              {adding ? '...' : '+ เพิ่ม'}
            </button>
          </div>

          {itemsLoading ? (
            <div className="text-center text-slate-400 text-xs py-3">กำลังโหลด...</div>
          ) : items.length === 0 ? (
            <div className="text-center text-slate-400 text-xs py-3 italic">ยังไม่มีรายการซ่อม</div>
          ) : (
            <ul className="space-y-1.5">
              {items.map(it => (
                <li key={it.id} className="flex items-center gap-3 bg-white border border-slate-200 rounded-lg px-3 py-2">
                  <span className="flex-1 text-sm text-slate-700">{it.name_th}</span>
                  <button onClick={() => setDeleteItem(it)} className="text-xs font-semibold text-red-500 hover:text-red-700">ลบ</button>
                </li>
              ))}
            </ul>
          )}

          <ConfirmDialog open={!!deleteItem} title="ลบรายการซ่อม" message={`ลบ "${deleteItem?.name_th}" ออกจากประเภทประกันนี้ใช่หรือไม่?`} confirmLabel="ลบ" onConfirm={handleRemoveItem} onCancel={() => setDeleteItem(null)} danger />
        </div>
      )}
    </div>
  )
}

// ══════════════════════════════════════════════════════════════
// USERS TAB
// ══════════════════════════════════════════════════════════════
interface AppUserRow {
  id: string
  username: string
  display_name: string
  role: 'admin' | 'manager' | 'viewer'
  is_active: boolean
  last_login: string | null
  created_at: string
}

function UsersTab() {
  const { user: currentUser } = useAuth()
  const [data, setData]   = useState<AppUserRow[]>([])
  const [loading, setLoading] = useState(true)
  const [modal, setModal] = useState<'add' | 'edit' | null>(null)
  const [editTarget, setEditTarget] = useState<AppUserRow | null>(null)
  const [deleteTarget, setDeleteTarget] = useState<AppUserRow | null>(null)
  const EMPTY = { username: '', password: '', display_name: '', role: 'viewer' as AppUserRow['role'], is_active: true }
  const [form, setForm]   = useState(EMPTY)
  const [saving, setSaving]   = useState(false)
  const [error, setError]     = useState('')

  const isAdmin = currentUser?.role === 'admin'

  const load = useCallback(async () => {
    setLoading(true)
    const { data: d } = await supabase.from('app_users').select('id, username, display_name, role, is_active, last_login, created_at').order('username')
    setData((d ?? []) as AppUserRow[])
    setLoading(false)
  }, [])
  useEffect(() => { load() }, [load])

  async function sha256hex(text: string) {
    const buf = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text))
    return Array.from(new Uint8Array(buf)).map(b => b.toString(16).padStart(2, '0')).join('')
  }

  function openAdd() { setForm(EMPTY); setError(''); setEditTarget(null); setModal('add') }
  function openEdit(u: AppUserRow) {
    setEditTarget(u)
    setForm({ username: u.username, password: '', display_name: u.display_name, role: u.role, is_active: u.is_active })
    setError(''); setModal('edit')
  }
  async function handleSave() {
    if (!form.username.trim() || !form.display_name.trim()) { setError('กรุณากรอก Username และชื่อ'); return }
    if (modal === 'add' && !form.password) { setError('กรุณากรอก Password สำหรับ user ใหม่'); return }
    setSaving(true); setError('')
    try {
      if (modal === 'add') {
        const hash = await sha256hex(form.password)
        const { error: e } = await supabase.from('app_users').insert({ username: form.username.trim().toLowerCase(), password_hash: hash, display_name: form.display_name.trim(), role: form.role, is_active: form.is_active })
        if (e) throw e
      } else if (editTarget) {
        const payload: Record<string, unknown> = { display_name: form.display_name.trim(), role: form.role, is_active: form.is_active, updated_at: new Date().toISOString() }
        if (form.password) payload.password_hash = await sha256hex(form.password)
        const { error: e } = await supabase.from('app_users').update(payload).eq('id', editTarget.id)
        if (e) throw e
      }
      setModal(null); await load()
    } catch (e: unknown) { setError(e instanceof Error ? e.message : 'เกิดข้อผิดพลาด') }
    finally { setSaving(false) }
  }
  async function handleToggle() {
    if (!deleteTarget) return
    await supabase.from('app_users').update({ is_active: !deleteTarget.is_active, updated_at: new Date().toISOString() }).eq('id', deleteTarget.id)
    setDeleteTarget(null); await load()
  }

  const ROLE_CLS: Record<string, string> = { admin: 'bg-red-50 text-red-700', manager: 'bg-blue-50 text-blue-700', viewer: 'bg-slate-100 text-slate-500' }
  const ROLE_LABEL: Record<string, string> = { admin: '🔑 Admin', manager: '✏️ Manager', viewer: '👁️ Viewer' }

  return (
    <>
      <div className="flex items-center justify-between mb-4">
        <div className="text-xs text-slate-500 bg-amber-50 border border-amber-200 rounded-xl px-3 py-2">
          ⚠️ เฉพาะ <strong>Admin</strong> เท่านั้นที่จัดการ User ได้
        </div>
        {isAdmin && <button onClick={openAdd} className="px-4 py-2 bg-blue-600 hover:bg-blue-700 text-white text-sm font-semibold rounded-xl">+ เพิ่ม User</button>}
      </div>
      <div className="bg-white rounded-2xl border border-slate-200 shadow-sm overflow-hidden">
        <DataTable
          columns={[
            { key: 'username',     label: 'Username',     width: '140px' },
            { key: 'display_name', label: 'ชื่อแสดง' },
            { key: 'role',         label: 'Role',         width: '120px' },
            { key: 'status',       label: 'สถานะ',        width: '80px' },
            { key: 'last_login',   label: 'Login ล่าสุด', width: '130px' },
          ]}
          data={data} loading={loading}
          onEdit={isAdmin ? openEdit : undefined}
          onDelete={isAdmin ? setDeleteTarget : undefined}
          renderCell={(row, ck) => {
            const u = row as unknown as AppUserRow
            if (ck === 'username')     return <span className="font-mono text-xs font-bold text-slate-700 bg-slate-100 px-2 py-0.5 rounded-md">{u.username}</span>
            if (ck === 'display_name') return <span className="font-semibold text-slate-800">{u.display_name}{u.id === currentUser?.id && <span className="ml-2 text-[10px] bg-blue-100 text-blue-600 px-1.5 py-0.5 rounded-full font-semibold">คุณ</span>}</span>
            if (ck === 'role')         return <span className={`px-2.5 py-1 rounded-full text-xs font-semibold ${ROLE_CLS[u.role] ?? ''}`}>{ROLE_LABEL[u.role] ?? u.role}</span>
            if (ck === 'status')       return <span className={`inline-flex items-center gap-1.5 px-2.5 py-0.5 rounded-full text-xs font-semibold whitespace-nowrap border ${u.is_active ? 'bg-emerald-50 text-emerald-700 border-emerald-200' : 'bg-slate-100 text-slate-400 border-slate-200'}`}><span className={`w-1.5 h-1.5 rounded-full ${u.is_active ? 'bg-emerald-500' : 'bg-slate-400'}`} />{u.is_active ? 'ใช้งาน' : 'ปิด'}</span>
            if (ck === 'last_login')   return <span className="text-xs text-slate-400">{u.last_login ? formatDate(u.last_login) : '—'}</span>
            return null
          }}
        />
      </div>

      <Modal open={modal !== null} title={modal === 'add' ? 'เพิ่ม User' : 'แก้ไข User'} onClose={() => setModal(null)}>
        <div className="space-y-4">
          {error && <div className="bg-red-50 border border-red-200 text-red-600 text-sm px-4 py-3 rounded-xl">{error}</div>}
          <div className="grid grid-cols-2 gap-4">
            <Field label="Username" required>
              <input className={inputCls + ' font-mono'} value={form.username} onChange={e => setForm(p => ({ ...p, username: e.target.value }))} disabled={modal === 'edit'} placeholder="ตัวพิมพ์เล็กเท่านั้น" />
            </Field>
            <Field label="Role">
              <select className={inputCls} value={form.role} onChange={e => setForm(p => ({ ...p, role: e.target.value as AppUserRow['role'] }))}>
                <option value="admin">🔑 Admin — จัดการได้ทุกอย่าง</option>
                <option value="manager">✏️ Manager — แก้ไขข้อมูลได้</option>
                <option value="viewer">👁️ Viewer — ดูข้อมูลเท่านั้น</option>
              </select>
            </Field>
          </div>
          <Field label="ชื่อแสดง" required>
            <input className={inputCls} value={form.display_name} onChange={e => setForm(p => ({ ...p, display_name: e.target.value }))} />
          </Field>
          <Field label={modal === 'edit' ? 'Password ใหม่ (เว้นว่าง = ไม่เปลี่ยน)' : 'Password'} required={modal === 'add'}>
            <input type="password" className={inputCls} value={form.password} onChange={e => setForm(p => ({ ...p, password: e.target.value }))} placeholder={modal === 'edit' ? 'เว้นว่างถ้าไม่ต้องการเปลี่ยน' : 'กรอก Password'} />
          </Field>
          <Field label="สถานะ">
            <div className="flex gap-4 pt-1">
              <label className="flex items-center gap-2 cursor-pointer"><input type="radio" checked={form.is_active} onChange={() => setForm(p => ({ ...p, is_active: true }))} className="accent-blue-600" /><span className="text-sm">ใช้งาน</span></label>
              <label className="flex items-center gap-2 cursor-pointer"><input type="radio" checked={!form.is_active} onChange={() => setForm(p => ({ ...p, is_active: false }))} className="accent-slate-400" /><span className="text-sm text-slate-500">ปิด</span></label>
            </div>
          </Field>
          <div className="flex gap-3 justify-end pt-2 border-t border-slate-100">
            <button onClick={() => setModal(null)} className="px-5 py-2.5 text-sm font-semibold text-slate-600 bg-slate-100 hover:bg-slate-200 rounded-xl">ยกเลิก</button>
            <button onClick={handleSave} disabled={saving} className="px-5 py-2.5 text-sm font-semibold text-white bg-blue-600 hover:bg-blue-700 disabled:opacity-50 rounded-xl">{saving ? 'กำลังบันทึก...' : 'บันทึก'}</button>
          </div>
        </div>
      </Modal>
      <ConfirmDialog open={!!deleteTarget} title={deleteTarget?.is_active ? 'ปิดการใช้งาน User' : 'เปิดใช้งาน User'} message={`${deleteTarget?.is_active ? 'ปิด' : 'เปิด'}การใช้งาน "${deleteTarget?.display_name}" (${deleteTarget?.username}) ใช่หรือไม่?`} confirmLabel={deleteTarget?.is_active ? 'ปิดการใช้งาน' : 'เปิดใช้งาน'} onConfirm={handleToggle} onCancel={() => setDeleteTarget(null)} danger={deleteTarget?.is_active} />
    </>
  )
}

// ══════════════════════════════════════════════════════════════
// APPROVER CONFIGS TAB
// ══════════════════════════════════════════════════════════════
interface ApproverConfig {
  id: string
  name: string
  email: string
  role: 'approver' | 'cc'
  is_active: boolean
  created_at: string
}

function ApproverConfigsTab() {
  const [data, setData] = useState<ApproverConfig[]>([])
  const [loading, setLoading] = useState(true)
  const [modal, setModal] = useState<'add' | 'edit' | null>(null)
  const [editTarget, setEditTarget] = useState<ApproverConfig | null>(null)
  const [deleteTarget, setDeleteTarget] = useState<ApproverConfig | null>(null)
  const EMPTY = { name: '', email: '', role: 'approver' as 'approver' | 'cc', is_active: true }
  const [form, setForm] = useState(EMPTY)
  const [saving, setSaving] = useState(false)
  const [error, setError] = useState('')

  const load = useCallback(async () => {
    setLoading(true)
    const { data: d } = await supabase
      .from('approver_configs')
      .select('*')
      .order('name')
    setData((d ?? []) as ApproverConfig[])
    setLoading(false)
  }, [])

  useEffect(() => { load() }, [load])

  function openAdd() { setForm(EMPTY); setError(''); setEditTarget(null); setModal('add') }
  function openEdit(a: ApproverConfig) {
    setEditTarget(a)
    setForm({ name: a.name, email: a.email, role: a.role, is_active: a.is_active })
    setError(''); setModal('edit')
  }

  async function handleSave() {
    if (!form.name.trim() || !form.email.trim()) { setError('กรุณากรอกชื่อและอีเมล'); return }
    setSaving(true); setError('')
    try {
      const payload = { name: form.name.trim(), email: form.email.trim().toLowerCase(), role: form.role, is_active: form.is_active }
      if (modal === 'add') {
        const { error: e } = await supabase.from('approver_configs').insert(payload)
        if (e) throw e
      } else if (editTarget) {
        const { error: e } = await supabase.from('approver_configs').update({ ...payload, updated_at: new Date().toISOString() }).eq('id', editTarget.id)
        if (e) throw e
      }
      setModal(null); await load()
    } catch (e: unknown) { setError(e instanceof Error ? e.message : 'เกิดข้อผิดพลาด') }
    finally { setSaving(false) }
  }

  async function handleDelete() {
    if (!deleteTarget) return
    await supabase.from('approver_configs').delete().eq('id', deleteTarget.id)
    setDeleteTarget(null); await load()
  }

  const f = (k: string, v: string | boolean) => setForm(p => ({ ...p, [k]: v }))

  const approvers = data.filter(a => a.role === 'approver')
  const cc = data.filter(a => a.role === 'cc')

  return (
    <>
      {/* Header */}
      <div className="flex items-center justify-between mb-4">
        <div className="flex gap-2 text-xs">
          <span className="bg-blue-50 text-blue-700 px-2.5 py-1 rounded-full font-medium">{approvers.length} ผู้อนุมัติ</span>
          <span className="bg-slate-100 text-slate-600 px-2.5 py-1 rounded-full font-medium">{cc.length} สำเนา (CC)</span>
        </div>
        <button onClick={openAdd} className="px-4 py-2 bg-blue-600 hover:bg-blue-700 text-white text-sm font-semibold rounded-xl">+ เพิ่มผู้อนุมัติ</button>
      </div>

      {/* Info banner */}
      <div className="mb-4 p-3 bg-amber-50 border border-amber-200 rounded-xl text-xs text-amber-700 flex items-start gap-2">
        <svg className="w-4 h-4 shrink-0 mt-0.5" fill="none" viewBox="0 0 24 24" stroke="currentColor" strokeWidth={2}><path strokeLinecap="round" strokeLinejoin="round" d="M13 16h-1v-4h-1m1-4h.01M21 12a9 9 0 11-18 0 9 9 0 0118 0z" /></svg>
        <span>เมื่อมีคำขอต่ออายุประกัน ระบบจะส่งอีเมลแจ้งไปยัง <strong>ผู้อนุมัติ</strong> ทุกคน และส่งสำเนาไปยัง <strong>CC</strong> เพื่อรับทราบ ผู้อนุมัติสามารถอนุมัติ/ปฏิเสธผ่านลิงก์ในอีเมลโดยไม่ต้อง Login</span>
      </div>

      <div className="bg-white rounded-2xl border border-slate-200 shadow-sm overflow-hidden">
        <DataTable
          columns={[
            { key: 'name',  label: 'ชื่อ-ตำแหน่ง'    },
            { key: 'email', label: 'อีเมล',  width: '260px' },
            { key: 'role',  label: 'บทบาท',  width: '120px' },
            { key: 'status', label: 'สถานะ', width: '90px'  },
          ]}
          data={data}
          loading={loading}
          onEdit={openEdit}
          onDelete={setDeleteTarget}
          renderCell={(row, col) => {
            if (col === 'name')  return <span className="font-semibold text-slate-800">{row.name}</span>
            if (col === 'email') return <span className="font-mono text-xs text-slate-600">{row.email}</span>
            if (col === 'role')  return (
              <span className={`px-2.5 py-1 rounded-full text-xs font-semibold ${
                row.role === 'approver' ? 'bg-blue-50 text-blue-700' : 'bg-slate-100 text-slate-500'
              }`}>
                {row.role === 'approver' ? '✅ ผู้อนุมัติ' : '📋 CC'}
              </span>
            )
            if (col === 'status') return (
              <span className={`inline-flex items-center gap-1.5 px-2.5 py-0.5 rounded-full text-xs font-semibold whitespace-nowrap border ${
                row.is_active ? 'bg-emerald-50 text-emerald-700 border-emerald-200' : 'bg-slate-100 text-slate-400 border-slate-200'
              }`}><span className={`w-1.5 h-1.5 rounded-full ${row.is_active ? 'bg-emerald-500' : 'bg-slate-400'}`} />{row.is_active ? 'ใช้งาน' : 'ปิด'}</span>
            )
            return null
          }}
        />
      </div>

      {/* Modal */}
      <Modal open={modal !== null} title={modal === 'add' ? 'เพิ่มผู้อนุมัติ' : 'แก้ไขผู้อนุมัติ'} onClose={() => setModal(null)}>
        <div className="space-y-4">
          {error && <div className="bg-red-50 border border-red-200 text-red-600 text-sm px-4 py-3 rounded-xl">{error}</div>}
          <Field label="ชื่อ-ตำแหน่ง" required>
            <input className={inputCls} value={form.name} onChange={e => f('name', e.target.value)} placeholder="เช่น ผู้จัดการฝ่ายบริการลูกค้า" />
          </Field>
          <Field label="อีเมล" required>
            <input type="email" className={inputCls + ' font-mono'} value={form.email} onChange={e => f('email', e.target.value)} placeholder="name@sena.co.th" />
          </Field>
          <Field label="บทบาท" required>
            <select className={inputCls} value={form.role} onChange={e => f('role', e.target.value)}>
              <option value="approver">✅ ผู้อนุมัติ (Approver) — มีสิทธิ์อนุมัติ/ปฏิเสธ</option>
              <option value="cc">📋 สำเนา (CC) — รับแจ้งเพื่อทราบเท่านั้น</option>
            </select>
          </Field>
          <Field label="สถานะ">
            <div className="flex gap-4 pt-1">
              <label className="flex items-center gap-2 cursor-pointer">
                <input type="radio" name="is_active" checked={form.is_active} onChange={() => f('is_active', true)} className="accent-blue-600" />
                <span className="text-sm text-slate-700">ใช้งาน</span>
              </label>
              <label className="flex items-center gap-2 cursor-pointer">
                <input type="radio" name="is_active" checked={!form.is_active} onChange={() => f('is_active', false)} className="accent-slate-400" />
                <span className="text-sm text-slate-500">ปิด</span>
              </label>
            </div>
          </Field>
          <div className="flex gap-3 justify-end pt-2 border-t border-slate-100">
            <button onClick={() => setModal(null)} className="px-5 py-2.5 text-sm font-semibold text-slate-600 bg-slate-100 hover:bg-slate-200 rounded-xl">ยกเลิก</button>
            <button onClick={handleSave} disabled={saving} className="px-5 py-2.5 text-sm font-semibold text-white bg-blue-600 hover:bg-blue-700 disabled:opacity-50 rounded-xl">{saving ? 'กำลังบันทึก...' : 'บันทึก'}</button>
          </div>
        </div>
      </Modal>

      <ConfirmDialog
        open={!!deleteTarget}
        title="ลบผู้อนุมัติ"
        message={`ลบ "${deleteTarget?.name}" (${deleteTarget?.email}) ออกจากระบบใช่หรือไม่?`}
        confirmLabel="ลบ"
        onConfirm={handleDelete}
        onCancel={() => setDeleteTarget(null)}
        danger
      />
    </>
  )
}

// ══════════════════════════════════════════════════════════════
// MAIN SETTINGS PAGE
// ══════════════════════════════════════════════════════════════
export default function Settings() {
  const [tab, setTab] = useState<TabKey>('projects')

  return (
    <div className="flex gap-6 items-start">

      {/* Sidebar nav */}
      <aside className="w-56 shrink-0 sticky top-0">
        <nav className="bg-white rounded-2xl border border-slate-200 shadow-sm overflow-hidden">
          {TAB_GROUPS.map((group, gi) => (
            <div key={group.label} className={gi > 0 ? 'border-t border-slate-100' : ''}>
              <p className="text-[10px] font-bold text-slate-400 uppercase tracking-widest px-4 pt-3 pb-1.5">{group.label}</p>
              {group.items.map(key => (
                <button
                  key={key}
                  onClick={() => setTab(key)}
                  className={`w-full flex items-center gap-2.5 px-4 py-2.5 text-left transition-all border-r-[3px] ${
                    tab === key
                      ? 'bg-blue-50 text-blue-700 font-semibold border-blue-600'
                      : 'text-slate-600 hover:bg-slate-50 border-transparent'
                  }`}
                >
                  <span className="shrink-0 opacity-60">{Icons[key]}</span>
                  <span className="text-sm leading-tight">{TAB_LABELS[key]}</span>
                </button>
              ))}
              <div className="h-1" />
            </div>
          ))}
        </nav>
      </aside>

      {/* Content */}
      <div className="flex-1 min-w-0">
        <div className="flex items-center gap-3 mb-5">
          <div className="w-10 h-10 bg-slate-50 border border-slate-200 rounded-xl flex items-center justify-center text-slate-500 shrink-0">
            {Icons[tab]}
          </div>
          <div>
            <h2 className="text-lg font-bold text-slate-900 leading-tight">{TAB_LABELS[tab]}</h2>
            <p className="text-sm text-slate-500 mt-0.5">จัดการข้อมูล{TAB_LABELS[tab]}</p>
          </div>
        </div>

        {tab === 'projects'              && <ProjectsTab />}
        {tab === 'units'                 && <UnitsTab />}

        {tab === 'product' && (
          <RefDataCrudTab
            table="product"
            orderBy="name_en"
            addLabel="+ เพิ่ม Product"
            modalTitle="Product"
            fields={[
              { key: 'name_th', label: 'ชื่อ (ไทย)', required: true },
              { key: 'name_en', label: 'ชื่อ (EN)', required: true, mono: true },
              { key: 'unit_warranty_type_codes',   label: 'Unit Warranty Type Codes',   type: 'tags', hint: 'Codes คั่นด้วย comma เช่น STRUCTURE,PAINT,MEP' },
              { key: 'common_warranty_type_codes', label: 'Common Area Warranty Codes', type: 'tags', hint: 'Codes คั่นด้วย comma เช่น STRUCTURE,COMMON_EQUIPMENT' },
              { key: 'is_active', label: 'สถานะ', type: 'checkbox' },
            ]}
            columns={[
              { key: 'name_th', label: 'ชื่อ (ไทย)', render: r => <span className="font-semibold text-slate-800">{String(r.name_th ?? '—')}</span> },
              { key: 'name_en', label: 'ชื่อ (EN)', render: r => <span className="font-mono text-xs font-bold text-blue-700 bg-blue-50 px-2 py-0.5 rounded-md">{String(r.name_en ?? '—')}</span> },
              { key: 'unit_warranty_type_codes',   label: 'Unit Codes',   render: r => <span className="font-mono text-[11px] text-slate-600">{Array.isArray(r.unit_warranty_type_codes)   ? (r.unit_warranty_type_codes   as string[]).join(', ') : '—'}</span> },
              { key: 'common_warranty_type_codes', label: 'Common Codes', render: r => <span className="font-mono text-[11px] text-slate-600">{Array.isArray(r.common_warranty_type_codes) ? (r.common_warranty_type_codes as string[]).join(', ') : '—'}</span> },
              { key: 'is_active', label: 'สถานะ', width: '80px', render: r => <span className={`inline-flex items-center gap-1.5 px-2.5 py-0.5 rounded-full text-xs font-semibold whitespace-nowrap border ${r.is_active ? 'bg-emerald-50 text-emerald-700 border-emerald-200' : 'bg-slate-100 text-slate-400 border-slate-200'}`}><span className={`w-1.5 h-1.5 rounded-full ${r.is_active ? 'bg-emerald-500' : 'bg-slate-400'}`} />{r.is_active ? 'ใช้งาน' : 'ปิด'}</span> },
            ]}
          />
        )}

        {tab === 'property_types' && (
          <RefDataCrudTab
            table="property_types"
            orderBy="name_th"
            addLabel="+ เพิ่มประเภทอสังหา"
            modalTitle="ประเภทอสังหา"
            fields={[
              { key: 'name_th', label: 'ชื่อ (ไทย)', required: true },
              { key: 'name_en', label: 'ชื่อ (EN)' },
              { key: 'is_active', label: 'สถานะ', type: 'checkbox' },
            ]}
            columns={[
              { key: 'name_th', label: 'ชื่อ (ไทย)', render: r => <span className="font-semibold text-slate-800">{String(r.name_th ?? '—')}</span> },
              { key: 'name_en', label: 'ชื่อ (EN)' },
              { key: 'is_active', label: 'สถานะ', width: '80px', render: r => <span className={`inline-flex items-center gap-1.5 px-2.5 py-0.5 rounded-full text-xs font-semibold whitespace-nowrap border ${r.is_active ? 'bg-emerald-50 text-emerald-700 border-emerald-200' : 'bg-slate-100 text-slate-400 border-slate-200'}`}><span className={`w-1.5 h-1.5 rounded-full ${r.is_active ? 'bg-emerald-500' : 'bg-slate-400'}`} />{r.is_active ? 'ใช้งาน' : 'ปิด'}</span> },
            ]}
          />
        )}

        {tab === 'warranty_types_unit'   && <WarrantyTypesCrudTab scope="unit" />}
        {tab === 'warranty_types_common'  && <WarrantyTypesCrudTab scope="common" />}

        {tab === 'asset_scopes' && (
          <RefDataCrudTab
            table="asset_scopes"
            orderBy="name_en"
            addLabel="+ เพิ่มขอบเขตทรัพย์สิน"
            modalTitle="ขอบเขตทรัพย์สิน"
            fields={[
              { key: 'name_en', label: 'Code (EN)', required: true, mono: true, hint: 'เช่น UNIT, COMMON_AREA' },
              { key: 'name_th', label: 'ชื่อ (ไทย)', required: true },
            ]}
            columns={[
              { key: 'name_en', label: 'Code (EN)', render: r => <span className="font-mono font-bold text-xs text-indigo-700 bg-indigo-50 px-2 py-0.5 rounded-md">{String(r.name_en ?? '—')}</span> },
              { key: 'name_th', label: 'ชื่อ (ไทย)', render: r => <span className="font-semibold text-slate-800">{String(r.name_th ?? '—')}</span> },
            ]}
          />
        )}

        {tab === 'base_date_types' && (
          <RefDataCrudTab
            table="base_date_types"
            orderBy="name_en"
            addLabel="+ เพิ่มประเภทวันเริ่มนับ"
            modalTitle="ประเภทวันเริ่มนับ"
            fields={[
              { key: 'name_en',     label: 'Code (EN)',   required: true, mono: true, hint: 'เช่น TRANSFER_DATE, BUILDING_REG' },
              { key: 'name_th',     label: 'ชื่อ (ไทย)', required: true },
              { key: 'description', label: 'คำอธิบาย',   type: 'textarea' },
            ]}
            columns={[
              { key: 'name_en',     label: 'Code (EN)',  render: r => <span className="font-mono font-bold text-xs text-teal-700 bg-teal-50 px-2 py-0.5 rounded-md">{String(r.name_en ?? '—')}</span> },
              { key: 'name_th',     label: 'ชื่อ (ไทย)', render: r => <span className="font-semibold text-slate-800">{String(r.name_th ?? '—')}</span> },
              { key: 'description', label: 'คำอธิบาย' },
            ]}
          />
        )}

        {tab === 'repair_items_unit' && <RepairItemsCrudTab scope="unit" />}
        {tab === 'repair_items_common' && <RepairItemsCrudTab scope="common" />}

        {tab === 'approver_configs' && <ApproverConfigsTab />}

        {tab === 'warranty_versions' && <WarrantyVersionsCrudTab />}

        {tab === 'users' && <UsersTab />}
      </div>
    </div>
  )
}
