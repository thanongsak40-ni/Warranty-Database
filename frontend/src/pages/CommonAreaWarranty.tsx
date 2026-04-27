import { useEffect, useState, useMemo, useCallback } from 'react'
import { supabase } from '../lib/supabase'
import Modal from '../components/Modal'
import SearchableSelect from '../components/SearchableSelect'
import Pagination from '../components/Pagination'
import EmptyState from '../components/EmptyState'

// ── Types ──────────────────────────────────────────────────────────────────
interface ProjectOption {
  id: string
  project_code: string
  name_th: string
  property_type_id: string | null
}

interface ProjectDetail {
  id: string
  project_code: string
  name_th: string
  name_en: string | null
  address: string | null
  building_registration_date: string | null
  is_active: boolean
  created_at: string
  property_types: { name_th: string } | null
}

interface CommonAreaStatus {
  id: string
  project_id: string
  project_code: string
  project_name: string
  property_type: string
  warranty_type: string
  warranty_type_code: string
  base_date: string
  expiry_date: string
  effective_expiry: string
  warranty_status: string
  days_remaining: number
}

interface WarrantyVersionOpt { id: string; version_code: string; name: string | null }
interface RepairItemRow {
  id: string
  name_th: string
  warranty_types: { code: string; name_th: string } | null
  warranty_versions: { version_code: string } | null
}

// ── Constants ──────────────────────────────────────────────────────────────
const WARRANTY_TYPE_CATEGORY: Record<string, string> = {
  STRUCTURE:         'โครงสร้าง',
  ARCHITECTURE_DECO: 'งานตกแต่ง',
  EQUIPMENT_FIXTURE: 'ส่วนควบ',
  COMMON_EQUIPMENT:  'อุปกรณ์ส่วนกลาง',
}

// ── Warranty type icons (monochrome SVG, matches other pages) ─────────────
const IconStructure = () => (
  <svg className="w-4 h-4" fill="none" stroke="currentColor" strokeWidth={1.8} viewBox="0 0 24 24">
    <path strokeLinecap="round" strokeLinejoin="round" d="M3 21h18M5 21V7l7-4 7 4v14M9 21v-6h6v6" />
  </svg>
)
const IconArchDeco = () => (
  <svg className="w-4 h-4" fill="none" stroke="currentColor" strokeWidth={1.8} viewBox="0 0 24 24">
    <path strokeLinecap="round" strokeLinejoin="round" d="M12 3l9 6-9 6-9-6 9-6zM3 15l9 6 9-6" />
  </svg>
)
const IconEquipmentFixture = () => (
  <svg className="w-4 h-4" fill="none" stroke="currentColor" strokeWidth={1.8} viewBox="0 0 24 24">
    <path strokeLinecap="round" strokeLinejoin="round" d="M10.325 4.317a1 1 0 011.35-.936l1.072.402a1 1 0 00.96-.125l.92-.736a1 1 0 011.388.09l.76.88a1 1 0 00.864.343l1.144-.095a1 1 0 011.035.962l.032 1.146a1 1 0 00.454.806l.983.588a1 1 0 01.345 1.32l-.53 1.023a1 1 0 000 .894l.53 1.023a1 1 0 01-.345 1.32l-.983.588a1 1 0 00-.454.806l-.032 1.146a1 1 0 01-1.035.962l-1.144-.095a1 1 0 00-.864.343l-.76.88a1 1 0 01-1.388.09l-.92-.736a1 1 0 00-.96-.125l-1.072.402a1 1 0 01-1.35-.936l-.013-1.146a1 1 0 00-.488-.85l-.99-.564a1 1 0 01-.35-1.317l.525-1.033a1 1 0 000-.904l-.525-1.033a1 1 0 01.35-1.317l.99-.564a1 1 0 00.488-.85l.013-1.146z" />
    <circle cx="12" cy="12" r="3" />
  </svg>
)
const IconCommonEquipment = () => (
  <svg className="w-4 h-4" fill="none" stroke="currentColor" strokeWidth={1.8} viewBox="0 0 24 24">
    <path strokeLinecap="round" strokeLinejoin="round" d="M14.7 6.3a1 1 0 000 1.4l1.6 1.6a1 1 0 001.4 0l3.77-3.77a6 6 0 01-7.94 7.94l-6.91 6.91a2.12 2.12 0 01-3-3l6.91-6.91a6 6 0 017.94-7.94l-3.76 3.76z" />
  </svg>
)
const IconShield = () => (
  <svg className="w-4 h-4" fill="none" stroke="currentColor" strokeWidth={1.8} viewBox="0 0 24 24">
    <path strokeLinecap="round" strokeLinejoin="round" d="M12 3l7.5 3.5v5c0 4.5-3 8.5-7.5 10C7 19.5 4 15.5 4 11.5v-5L12 3z" />
  </svg>
)

function WarrantyTypeIcon({ code }: { code: string }) {
  const Cmp =
    code === 'STRUCTURE'         ? IconStructure :
    code === 'ARCHITECTURE_DECO' ? IconArchDeco :
    code === 'EQUIPMENT_FIXTURE' ? IconEquipmentFixture :
    code === 'COMMON_EQUIPMENT'  ? IconCommonEquipment :
    IconShield
  return <span className="text-slate-400"><Cmp /></span>
}

const IconPencil = () => (
  <svg className="w-3.5 h-3.5" fill="none" stroke="currentColor" strokeWidth={2} viewBox="0 0 24 24">
    <path strokeLinecap="round" strokeLinejoin="round" d="M15.232 5.232l3.536 3.536M9 13l6.586-6.586a2 2 0 012.828 2.828L11.828 15.828a2 2 0 01-1.414.586H8v-2.414a2 2 0 01.586-1.414z" />
  </svg>
)

// ── Helpers ────────────────────────────────────────────────────────────────
function formatDate(d: string | null) {
  if (!d) return '—'
  return new Date(d).toLocaleDateString('th-TH', { day: 'numeric', month: 'short', year: 'numeric' })
}

function DaysChip({ status, days }: { status: string; days: number }) {
  if (status === 'expired')
    return <span className="inline-flex items-center px-2.5 py-1 rounded-full bg-slate-100 text-slate-500 text-xs font-semibold whitespace-nowrap border border-slate-200">— หมดแล้ว</span>
  if (days <= 30)
    return <span className="inline-flex items-center px-2.5 py-1 rounded-full bg-red-50 text-red-700 text-xs font-bold tabular-nums whitespace-nowrap border border-red-200">{days} วัน</span>
  if (days <= 90)
    return <span className="inline-flex items-center px-2.5 py-1 rounded-full bg-amber-50 text-amber-700 text-xs font-bold tabular-nums whitespace-nowrap border border-amber-200">{days} วัน</span>
  return <span className="inline-flex items-center px-2.5 py-1 rounded-full bg-slate-50 text-slate-600 text-xs font-medium tabular-nums whitespace-nowrap border border-slate-200">{days.toLocaleString()} วัน</span>
}

function StatusDot({ status, days }: { status: string; days: number }) {
  if (status === 'expired') return <span className="w-2 h-2 rounded-full bg-slate-300 inline-block" />
  if (days <= 30)           return <span className="w-2 h-2 rounded-full bg-red-500 inline-block animate-pulse" />
  if (days <= 90)           return <span className="w-2 h-2 rounded-full bg-amber-400 inline-block" />
  return                           <span className="w-2 h-2 rounded-full bg-emerald-500 inline-block" />
}

const inputCls = "w-full border border-slate-200 rounded-xl px-3.5 py-2.5 text-sm focus:outline-none focus:ring-2 focus:ring-blue-500 transition-shadow"

function InfoRow({ label, value, mono }: { label: string; value: React.ReactNode; mono?: boolean }) {
  return (
    <tr className="border-b border-slate-100 last:border-0">
      <td className="py-2.5 pr-4 text-xs font-medium text-slate-500 whitespace-nowrap w-44">{label}</td>
      <td className={`py-2.5 text-sm text-slate-800 font-medium ${mono ? 'font-mono' : ''}`}>
        {value ?? <span className="text-slate-300">—</span>}
      </td>
    </tr>
  )
}

const IconBuilding = () => (
  <svg className="w-4 h-4" fill="none" stroke="currentColor" strokeWidth={1.8} viewBox="0 0 24 24">
    <path strokeLinecap="round" strokeLinejoin="round" d="M3 21h18M9 21V7l7-4v18M9 7H5v14" />
    <path strokeLinecap="round" strokeLinejoin="round" d="M13 10h2m-2 4h2m-2 4h2" />
  </svg>
)

function daysSince(d: string | null | undefined): number | null {
  if (!d) return null
  return Math.floor((Date.now() - new Date(d).getTime()) / 86400000)
}

// ═══════════════════════════════════════════════════════════════════════════
// MAIN PAGE
// ═══════════════════════════════════════════════════════════════════════════
export default function CommonAreaWarranty() {
  const [data, setData]               = useState<CommonAreaStatus[]>([])
  const [projects, setProjects]       = useState<ProjectOption[]>([])
  const [filterProject, setFilterProject] = useState('')
  const [search, setSearch]           = useState('')
  const [loading, setLoading]         = useState(true)
  const [page, setPage]               = useState(1)
  const [projectDetail, setProjectDetail] = useState<ProjectDetail | null>(null)
  const [unitCount, setUnitCount]     = useState<number>(0)

  // ── Repair items (COMMON_AREA scope) ───────────────────────────────────
  const [warrantyVersions, setWarrantyVersions] = useState<WarrantyVersionOpt[]>([])
  const [filterPv, setFilterPv]             = useState('')
  const [repairItems, setRepairItems]       = useState<RepairItemRow[]>([])
  const [repairLoading, setRepairLoading]   = useState(false)
  const [repairPage, setRepairPage]         = useState(1)

  // ── Edit/Extend modal ──────────────────────────────────────────────────
  const [extModal, setExtModal]       = useState(false)
  const [extTarget, setExtTarget]     = useState<CommonAreaStatus | null>(null)
  const [extDate, setExtDate]         = useState('')
  const [extSaving, setExtSaving]     = useState(false)
  const [extError, setExtError]       = useState('')

  // ── Load projects (all active, no auto-select) ────────────────────────
  useEffect(() => {
    supabase
      .from('projects')
      .select('id, project_code, name_th, property_type_id')
      .eq('is_active', true)
      .order('project_code')
      .then(({ data: projs }) => {
        const list = (projs ?? []) as ProjectOption[]
        setProjects(list)
        if (list.length > 0) setFilterProject(list[0].id)
      })
  }, [])

  const selectedProjectPropTypeId = projects.find(p => p.id === filterProject)?.property_type_id ?? null

  // ── Load project detail + unit count ───────────────────────────────────
  useEffect(() => {
    if (!filterProject) { setProjectDetail(null); setUnitCount(0); return }
    (async () => {
      const [{ data: pd }, { count }] = await Promise.all([
        supabase.from('projects')
          .select('id, project_code, name_th, name_en, address, building_registration_date, is_active, created_at, property_types(name_th)')
          .eq('id', filterProject)
          .single(),
        supabase.from('units')
          .select('id', { count: 'exact', head: true })
          .eq('project_id', filterProject)
          .eq('is_active', true),
      ])
      setProjectDetail(pd as unknown as ProjectDetail)
      setUnitCount(count ?? 0)
    })()
  }, [filterProject])

  // ── Load warranties ────────────────────────────────────────────────────
  const loadData = useCallback(() => {
    if (!filterProject) return
    setLoading(true)
    supabase
      .from('v_common_area_warranty_status')
      .select('*')
      .eq('project_id', filterProject)
      .order('warranty_type')
      .then(({ data: rows }) => { setData(rows ?? []); setLoading(false) })
  }, [filterProject])

  useEffect(() => { loadData() }, [loadData])

  // ── Load COMMON_AREA policy versions (กรองตาม property_type ของโครงการ) ──
  useEffect(() => {
    (async () => {
      const { data: scope } = await supabase.from('asset_scopes').select('id').eq('name_en', 'COMMON_AREA').single()
      const commonScopeId = scope?.id
      if (!commonScopeId) { setWarrantyVersions([]); return }
      // eslint-disable-next-line @typescript-eslint/no-explicit-any
      let q: any = supabase
        .from('warranty_versions')
        .select('id, version_code, name')
        .eq('asset_scope_id', commonScopeId)
        .eq('status', 'active')
        .order('version_code')
      if (selectedProjectPropTypeId) q = q.eq('property_type_id', selectedProjectPropTypeId)
      const { data: pvs } = await q
      setWarrantyVersions((pvs ?? []) as WarrantyVersionOpt[])
      setFilterPv('')
    })()
  }, [selectedProjectPropTypeId])

  useEffect(() => {
    (async () => {
      setRepairLoading(true)
      if (!filterProject) { setRepairItems([]); setRepairLoading(false); return }
      const { data: scope } = await supabase.from('asset_scopes').select('id').eq('name_en', 'COMMON_AREA').single()
      const commonScopeId = scope?.id
      if (!commonScopeId) { setRepairItems([]); setRepairLoading(false); return }

      // 1) หา warranty_type_ids ที่โครงการนี้มี coverage จริง
      const { data: covs } = await supabase
        .from('project_common_area_coverages')
        .select('warranty_type_id')
        .eq('project_id', filterProject)
      const allowedWtIds = Array.from(new Set((covs ?? []).map(c => c.warranty_type_id as string)))
      if (allowedWtIds.length === 0) { setRepairItems([]); setRepairLoading(false); return }

      // 2) หา PV ids ของ property_type ที่ตรงกับโครงการ
      let allowedPvIds: string[] | null = null
      if (selectedProjectPropTypeId) {
        const { data: pvs } = await supabase
          .from('warranty_versions')
          .select('id')
          .eq('asset_scope_id', commonScopeId)
          .eq('property_type_id', selectedProjectPropTypeId)
        allowedPvIds = (pvs ?? []).map(p => p.id as string)
        if (allowedPvIds.length === 0) { setRepairItems([]); setRepairLoading(false); return }
      }

      // 3) ดึง repair_items ที่ตรงทั้ง warranty_type ของโครงการ + PV ของ property_type
      // eslint-disable-next-line @typescript-eslint/no-explicit-any
      let q: any = supabase.from('repair_items')
        .select('id, name_th, warranty_type_id, warranty_version_id, warranty_types(code, name_th), warranty_versions(version_code)')
        .eq('asset_scope_id', commonScopeId)
        .eq('is_active', true)
        .in('warranty_type_id', allowedWtIds)
        .not('warranty_version_id', 'is', null)
        .order('name_th')
      if (filterPv) q = q.eq('warranty_version_id', filterPv)
      else if (allowedPvIds) q = q.in('warranty_version_id', allowedPvIds)
      const { data: rows } = await q
      setRepairItems((rows ?? []) as unknown as RepairItemRow[])
      setRepairPage(1)
      setRepairLoading(false)
    })()
  }, [filterPv, selectedProjectPropTypeId, filterProject])

  // ── Client-side search ─────────────────────────────────────────────────
  const filtered = useMemo(() => {
    setPage(1)
    if (!search) return data
    const s = search.toLowerCase()
    return data.filter(d =>
      d.warranty_type.toLowerCase().includes(s) ||
      d.project_code.toLowerCase().includes(s) ||
      d.project_name.toLowerCase().includes(s) ||
      (WARRANTY_TYPE_CATEGORY[d.warranty_type_code] ?? '').includes(s)
    )
  }, [data, search])

  const PAGE_SIZE = 10
  const paged = filtered.slice((page - 1) * PAGE_SIZE, page * PAGE_SIZE)

  const selectedProject = projects.find(p => p.id === filterProject)
  const projectOptions = useMemo(() => projects.map(p => ({ value: p.id, label: `${p.project_code} – ${p.name_th}` })), [projects])

  const [exporting, setExporting] = useState(false)

  // ── Export current view to CSV ─────────────────────────────────────────
  function handleExport() {
    if (exporting) return
    if (filtered.length === 0) { alert('ไม่มีข้อมูลให้ Export'); return }
    setExporting(true)
    try {
      const STATUS_TH: Record<string, string> = {
        active: 'ใช้งานได้', expiring_soon: 'ใกล้หมด', critical: 'วิกฤต', expired: 'หมดอายุ',
      }
      const headers = [
        'Project Code', 'ชื่อโครงการ', 'ประเภทอสังหา',
        'รายการ (Warranty Type)', 'รหัส', 'หมวดหมู่',
        'วันเริ่ม', 'วันสิ้นสุด (สัญญา)', 'วันสิ้นสุด (จริง)',
        'สถานะ', 'วันคงเหลือ',
      ]
      const rows = filtered.map(d => [
        d.project_code, d.project_name, d.property_type ?? '',
        d.warranty_type, d.warranty_type_code,
        WARRANTY_TYPE_CATEGORY[d.warranty_type_code] ?? d.warranty_type_code,
        d.base_date ?? '', d.expiry_date ?? '', d.effective_expiry ?? '',
        STATUS_TH[d.warranty_status] ?? d.warranty_status,
        d.days_remaining,
      ])
      const escapeCell = (v: string | number) => {
        const s = String(v ?? '')
        if (s.includes(',') || s.includes('"') || s.includes('\n')) return '"' + s.replace(/"/g, '""') + '"'
        return s
      }
      const csv = [headers, ...rows].map(r => r.map(escapeCell).join(',')).join('\r\n')
      const blob = new Blob(['\uFEFF' + csv], { type: 'text/csv;charset=utf-8;' })
      const url = URL.createObjectURL(blob)
      const today = new Date().toISOString().slice(0, 10)
      const projTag = selectedProject ? `_${selectedProject.project_code}` : ''
      const a = document.createElement('a')
      a.href = url
      a.download = `common_area_warranty${projTag}_${today}.csv`
      document.body.appendChild(a); a.click(); document.body.removeChild(a)
      URL.revokeObjectURL(url)
    } finally { setExporting(false) }
  }

  // ── Open edit modal ────────────────────────────────────────────────────
  function openEdit(row: CommonAreaStatus) {
    setExtTarget(row)
    setExtDate(row.effective_expiry ?? '')
    setExtError('')
    setExtModal(true)
  }

  // ── Save edit ──────────────────────────────────────────────────────────
  async function handleEditSave() {
    if (!extTarget) return
    if (!extDate) { setExtError('กรุณาระบุวันหมดอายุ'); return }
    setExtSaving(true); setExtError('')
    try {
      const { error } = await supabase
        .from('project_common_area_coverages')
        .update({
          extended_expiry_date: extDate,
          updated_at: new Date().toISOString(),
        })
        .eq('id', extTarget.id)
      if (error) throw error
      setExtModal(false)
      loadData()
    } catch (e: unknown) {
      setExtError(e instanceof Error ? e.message : 'เกิดข้อผิดพลาด')
    } finally {
      setExtSaving(false)
    }
  }

  // ── Render ─────────────────────────────────────────────────────────────
  return (
    <div className="space-y-5 max-w-full">

      {/* ── Header ── */}
      <div>
        <h1 className="text-2xl font-bold text-slate-800">ประกันส่วนกลาง</h1>
        <p className="text-slate-500 text-sm mt-1">
          {selectedProject
            ? <>
                <span className="font-mono font-semibold text-blue-700">{selectedProject.project_code}</span>
                {' · '}{selectedProject.name_th}{' · '}
                <span className="font-semibold text-slate-700">{filtered.length}</span> ประเภทประกัน
              </>
            : <><span className="font-semibold text-slate-700">{filtered.length}</span> ประเภทประกัน</>
          }
        </p>
      </div>

      {/* ── Filters ── */}
      <div className="flex gap-3 flex-wrap items-center">

        {/* Filter: โครงการ */}
        <SearchableSelect
          options={projectOptions}
          value={filterProject}
          onChange={setFilterProject}
          placeholder="— เลือกโครงการ —"
          className="min-w-[260px] max-w-sm"
        />

        {/* Search */}
        <div className="relative w-full sm:w-72">
          <span className="absolute left-3.5 top-1/2 -translate-y-1/2 text-slate-300 text-xs pointer-events-none">🔍</span>
          <input
            type="text"
            placeholder="ค้นหา ประเภทประกัน / หมวดหมู่..."
            value={search}
            onChange={e => setSearch(e.target.value)}
            className="w-full pl-9 pr-8 py-2.5 border border-slate-200 rounded-xl text-sm focus:outline-none focus:ring-2 focus:ring-blue-500"
          />
          {search && (
            <button
              onClick={() => setSearch('')}
              className="absolute right-3 top-1/2 -translate-y-1/2 text-slate-300 hover:text-slate-500 text-xs"
            >✕</button>
          )}
        </div>

        {/* Export */}
        <button
          onClick={handleExport}
          disabled={exporting || filtered.length === 0}
          title="Export ข้อมูลตาม Filter ปัจจุบัน"
          className="ml-auto inline-flex items-center gap-2 px-4 py-2.5 text-sm font-semibold text-white bg-emerald-600 hover:bg-emerald-700 disabled:opacity-50 disabled:cursor-not-allowed rounded-xl transition-colors"
        >
          {exporting ? (
            <><div className="w-4 h-4 border-2 border-white/30 border-t-white rounded-full animate-spin" />กำลัง Export...</>
          ) : (
            <>
              <svg className="w-4 h-4" fill="none" stroke="currentColor" strokeWidth={2} viewBox="0 0 24 24">
                <path strokeLinecap="round" strokeLinejoin="round" d="M4 16v2a2 2 0 002 2h12a2 2 0 002-2v-2M7 10l5 5 5-5M12 15V3" />
              </svg>
              Export Data ({filtered.length})
            </>
          )}
        </button>
      </div>

      {/* ── Project Detail ── */}
      {projectDetail && (
        <div className="bg-white rounded-xl border border-slate-200 shadow-sm overflow-hidden">
          <div className="px-5 py-4 border-b border-slate-100 flex items-center justify-between">
            <div className="flex items-center gap-2.5">
              <div className="text-slate-400"><IconBuilding /></div>
              <h2 className="text-base font-semibold text-slate-800 tracking-tight">ข้อมูลโครงการ</h2>
            </div>
            <span className={`inline-flex items-center px-2.5 py-1 rounded-md text-xs font-semibold border ${
              projectDetail.is_active
                ? 'bg-emerald-50 text-emerald-700 border-emerald-200'
                : 'bg-slate-100 text-slate-500 border-slate-200'
            }`}>
              {projectDetail.is_active ? 'ใช้งานอยู่' : 'ปิดใช้งาน'}
            </span>
          </div>

          <div className="px-5 py-2 grid grid-cols-1 md:grid-cols-2 gap-x-12">
            <table className="text-sm">
              <tbody>
                <InfoRow label="Project Code" value={<span className="font-mono font-bold text-blue-700">{projectDetail.project_code}</span>} />
                <InfoRow label="ชื่อโครงการ (ไทย)" value={projectDetail.name_th} />
                <InfoRow label="ชื่อโครงการ (EN)" value={projectDetail.name_en} />
                <InfoRow label="ประเภทโครงการ" value={projectDetail.property_types?.name_th} />
              </tbody>
            </table>

            <table className="text-sm">
              <tbody>
                <InfoRow
                  label="วันจดทะเบียนอาคารชุด"
                  value={projectDetail.building_registration_date
                    ? <>{formatDate(projectDetail.building_registration_date)} <span className="ml-2 text-xs text-slate-400">ผ่านมา {(daysSince(projectDetail.building_registration_date) ?? 0).toLocaleString()} วัน</span></>
                    : null}
                />
                <InfoRow label="จำนวนยูนิต" value={<span className="font-mono">{unitCount.toLocaleString()} ยูนิต</span>} />
                <InfoRow label="ประเภทประกันส่วนกลาง" value={<span className="font-mono">{data.length} ประเภท</span>} />
                <InfoRow label="วันที่สร้างข้อมูล" value={formatDate(projectDetail.created_at)} mono />
              </tbody>
            </table>
          </div>

          {projectDetail.address && (
            <div className="px-5 py-3 border-t border-slate-50 bg-slate-50/50">
              <span className="text-xs text-slate-400 mr-2">ที่อยู่โครงการ</span>
              <span className="text-xs text-slate-600">{projectDetail.address}</span>
            </div>
          )}
        </div>
      )}

      {/* ── Table ── */}
      <div className="bg-white rounded-2xl border border-slate-200 shadow-sm overflow-hidden">
        <div className="px-5 py-4 border-b border-slate-100 flex items-center gap-2.5">
          <div className="text-slate-400"><IconShield /></div>
          <div>
            <h2 className="text-base font-semibold text-slate-800 tracking-tight">รายการประกันส่วนกลาง</h2>
            <p className="text-xs text-slate-400 mt-0.5">{filtered.length} ประเภทประกัน</p>
          </div>
        </div>
        {!filterProject ? (
          <div className="flex items-center justify-center h-40 text-slate-400 text-sm">
            กรุณาเลือกโครงการเพื่อดูข้อมูลประกันส่วนกลาง
          </div>
        ) : loading ? (
          <div className="flex flex-col items-center justify-center h-48 gap-2">
            <div className="w-6 h-6 border-2 border-blue-500 border-t-transparent rounded-full animate-spin" />
            <span className="text-slate-400 text-sm">กำลังโหลด...</span>
          </div>
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full text-sm">
              <thead className="bg-slate-50 border-b border-slate-100">
                <tr className="text-slate-500 text-xs font-semibold uppercase tracking-wider">
                  <th className="text-left px-5 py-4 w-8"></th>
                  <th className="text-left px-5 py-4">รายการ</th>
                  <th className="text-left px-5 py-4">หมวดหมู่การรับประกัน</th>
                  <th className="text-left px-5 py-4">วันเริ่ม</th>
                  <th className="text-left px-5 py-4">วันสิ้นสุด</th>
                  <th className="text-right px-5 py-4">วันคงเหลือ</th>
                  <th className="px-5 py-4 w-28"></th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-100">
                {paged.length === 0 && <EmptyState colSpan={7} message="ไม่พบข้อมูลประกันส่วนกลาง" />}
                {paged.map(d => (
                  <tr key={d.id} className="hover:bg-slate-50/80 transition-colors">
                    {/* Status dot */}
                    <td className="pl-5 py-4">
                      <StatusDot status={d.warranty_status} days={d.days_remaining} />
                    </td>

                    {/* รายการ */}
                    <td className="px-5 py-4">
                      <div className="flex items-center gap-2">
                        <WarrantyTypeIcon code={d.warranty_type_code} />
                        <span className="font-semibold text-slate-800">{d.warranty_type}</span>
                      </div>
                    </td>

                    {/* หมวดหมู่ */}
                    <td className="px-5 py-4">
                      <span className="inline-flex px-2.5 py-1 rounded-md text-xs font-semibold bg-slate-100 text-slate-600">
                        {WARRANTY_TYPE_CATEGORY[d.warranty_type_code] ?? d.warranty_type_code}
                      </span>
                    </td>

                    {/* วันเริ่ม */}
                    <td className="px-5 py-4 font-mono text-slate-600 text-sm whitespace-nowrap">
                      {formatDate(d.base_date)}
                    </td>

                    {/* วันสิ้นสุด */}
                    <td className="px-5 py-4 whitespace-nowrap">
                      <span className="font-mono font-semibold text-slate-800 text-sm">
                        {formatDate(d.effective_expiry)}
                      </span>
                      {d.expiry_date !== d.effective_expiry && (
                        <div className="text-xs text-blue-500 mt-0.5 font-medium">มีการขยายแล้ว</div>
                      )}
                    </td>

                    {/* วันคงเหลือ */}
                    <td className="px-5 py-4 text-right whitespace-nowrap">
                      <DaysChip status={d.warranty_status} days={d.days_remaining} />
                    </td>

                    {/* แก้ไข */}
                    <td className="px-5 py-4 text-right">
                      <button
                        onClick={() => openEdit(d)}
                        className="inline-flex items-center gap-1.5 px-3 py-1.5 text-xs font-semibold text-slate-600 bg-white border border-slate-200 hover:border-slate-300 hover:bg-slate-50 rounded-lg transition-colors whitespace-nowrap"
                      >
                        <IconPencil />
                        แก้ไข
                      </button>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
        {!loading && filterProject && (
          <div className="px-5 py-3 border-t border-slate-100">
            <Pagination total={filtered.length} page={page} pageSize={PAGE_SIZE} onChange={setPage} />
          </div>
        )}
      </div>

      {/* ── Repair items (COMMON_AREA) ── */}
      <div className="bg-white rounded-2xl border border-slate-200 shadow-sm overflow-hidden">
        <div className="flex items-center justify-between px-5 py-4 border-b border-slate-100 gap-3 flex-wrap">
          <div className="flex items-center gap-2.5">
            <div className="text-slate-400">
              <svg className="w-4 h-4" fill="none" stroke="currentColor" strokeWidth={1.8} viewBox="0 0 24 24">
                <path strokeLinecap="round" strokeLinejoin="round" d="M4 6h16M4 10h16M4 14h8M4 18h5" />
              </svg>
            </div>
            <div>
              <h2 className="text-base font-semibold text-slate-800 tracking-tight">รายการซ่อมส่วนกลาง</h2>
              <p className="text-xs text-slate-400 mt-0.5">
                <span className="font-semibold text-slate-700">{repairItems.length}</span> รายการ
              </p>
            </div>
          </div>
          <select
            value={filterPv}
            onChange={e => setFilterPv(e.target.value)}
            className="border border-slate-200 rounded-xl px-3 py-2 text-sm focus:outline-none focus:ring-2 focus:ring-blue-500 min-w-[220px]"
          >
            <option value="">ทุก Warranty Version</option>
            {warrantyVersions.map(pv => (
              <option key={pv.id} value={pv.id}>
                {pv.version_code}{pv.name ? ` – ${pv.name}` : ''}
              </option>
            ))}
          </select>
        </div>

        {repairLoading ? (
          <div className="flex flex-col items-center justify-center h-40 gap-2">
            <div className="w-6 h-6 border-2 border-blue-500 border-t-transparent rounded-full animate-spin" />
            <span className="text-slate-400 text-sm">กำลังโหลด...</span>
          </div>
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full text-sm">
              <thead className="bg-slate-50 border-b border-slate-100">
                <tr className="text-slate-500 text-xs font-semibold uppercase tracking-wider">
                  <th className="text-left px-5 py-3">หมวดประกัน</th>
                  <th className="text-left px-5 py-3">รายการซ่อม</th>
                  <th className="text-left px-5 py-3">Warranty Version</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-100">
                {repairItems.length === 0 && <EmptyState colSpan={3} message="ไม่พบรายการซ่อม" />}
                {repairItems.slice((repairPage - 1) * PAGE_SIZE, repairPage * PAGE_SIZE).map(r => (
                  <tr key={r.id} className="hover:bg-slate-50/80 transition-colors">
                    <td className="px-5 py-3">
                      {r.warranty_types ? (
                        <div className="flex items-center gap-2">
                          <WarrantyTypeIcon code={r.warranty_types.code} />
                          <span className="text-slate-700">{r.warranty_types.name_th}</span>
                        </div>
                      ) : <span className="text-slate-300">—</span>}
                    </td>
                    <td className="px-5 py-3 font-medium text-slate-800">{r.name_th}</td>
                    <td className="px-5 py-3 font-mono text-xs text-slate-600">
                      {r.warranty_versions?.version_code ?? '—'}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
        {!repairLoading && repairItems.length > 0 && (
          <div className="px-5 py-3 border-t border-slate-100">
            <Pagination total={repairItems.length} page={repairPage} pageSize={PAGE_SIZE} onChange={setRepairPage} />
          </div>
        )}
      </div>

      {/* ── Edit Modal ── */}
      <Modal open={extModal} title="แก้ไขข้อมูลประกันส่วนกลาง" onClose={() => setExtModal(false)}>
        <div className="space-y-4">
          {extTarget && (
            <div className="bg-slate-50 rounded-xl p-4 text-sm">
              <div className="flex items-center gap-2 mb-1">
                <WarrantyTypeIcon code={extTarget.warranty_type_code} />
                <span className="font-bold text-slate-800">{extTarget.warranty_type}</span>
                <span className="text-xs text-slate-400">
                  · {WARRANTY_TYPE_CATEGORY[extTarget.warranty_type_code] ?? extTarget.warranty_type_code}
                </span>
              </div>
              <div className="flex gap-4 text-xs text-slate-500 mt-2">
                <span>วันเริ่ม: <span className="font-mono text-slate-700">{formatDate(extTarget.base_date)}</span></span>
                <span>หมดอายุปัจจุบัน: <span className="font-mono text-slate-700">{formatDate(extTarget.effective_expiry)}</span></span>
              </div>
            </div>
          )}

          {extError && (
            <div className="bg-red-50 border border-red-200 text-red-600 text-sm px-4 py-3 rounded-xl">{extError}</div>
          )}

          <div>
            <label className="block text-xs font-semibold text-slate-500 uppercase tracking-wide mb-1.5">
              วันสิ้นสุด (ใหม่) <span className="text-red-500">*</span>
            </label>
            <input
              type="date"
              className={inputCls}
              value={extDate}
              onChange={e => setExtDate(e.target.value)}
            />
          </div>

          <div className="flex gap-3 justify-end pt-2 border-t border-slate-100">
            <button
              onClick={() => setExtModal(false)}
              className="px-5 py-2.5 text-sm font-semibold text-slate-600 bg-slate-100 hover:bg-slate-200 rounded-xl"
            >
              ยกเลิก
            </button>
            <button
              onClick={handleEditSave}
              disabled={extSaving}
              className="px-5 py-2.5 text-sm font-semibold text-white bg-blue-600 hover:bg-blue-700 disabled:opacity-50 rounded-xl"
            >
              {extSaving ? 'กำลังบันทึก...' : 'บันทึก'}
            </button>
          </div>
        </div>
      </Modal>
    </div>
  )
}
