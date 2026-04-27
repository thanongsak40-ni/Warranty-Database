import { useEffect, useState, useCallback } from 'react'
import { useParams, useNavigate } from 'react-router-dom'
import { supabase } from '../lib/supabase'
import Modal from '../components/Modal'

// ── Types ──────────────────────────────────────────────────────
interface Coverage {
  id: string
  unit_id: string
  warranty_type_id: string
  base_date: string | null
  expiry_date: string | null
  extended_expiry_date: string | null
  effective_expiry: string | null
  warranty_status: string
  days_remaining: number
  notes: string | null
  warranty_types: {
    id: string
    name_th: string
    name_en: string | null
    code: string
  } | null
}

interface UnitInfo {
  id: string
  unit_number: string
  house_number: string | null
  sale_type: 'sena' | 'livnex' | 'rentnex'
  owner_name: string | null
  owner_contact: string | null
  transfer_date: string | null
  move_in_date: string | null
  lease_start_date: string | null
  notes: string | null
  projects: {
    project_code: string
    name_th: string
    name_en: string | null
    building_registration_date: string | null
    address: string | null
    property_types: { name_th: string } | null
  } | null
  warranty_version_id: string | null
  warranty_versions: { id: string; version_code: string; name: string | null; description: string | null } | null
}

interface PvRule {
  id: string
  duration_value: number
  duration_unit: string
  warranty_types: { code: string; name_th: string; name_en: string | null } | null
  base_date_types: { name_th: string | null; name_en: string | null } | null
}

interface Extension {
  id: string
  extension_type: string
  warranty_types: { name_th: string; code: string } | null
  original_expiry_date: string | null
  new_expiry_date: string | null
  reason: string
  status: string
  approved_by: string | null
  approved_at: string | null
  created_at: string
}

interface RepairItemRow {
  repair_item_id: string
  repair_item_name: string
}
interface WarrantyTypeGroup {
  warranty_type_id: string
  warranty_type_code: string
  warranty_type_name: string
  repair_items: RepairItemRow[]
}
interface RepairItemsResp {
  success: boolean
  unit_id: string
  unit_number: string
  sale_type: string
  brand: string
  property_type: string
  warranty_version_id: string | null
  warranty_version_code: string | null
  total_warranty_types: number
  total_repair_items: number
  data: WarrantyTypeGroup[]
}

// ── Helpers ────────────────────────────────────────────────────
function formatDate(d: string | null | undefined) {
  if (!d) return '—'
  return new Date(d).toLocaleDateString('th-TH', { day: 'numeric', month: 'short', year: 'numeric' })
}

function daysSince(d: string | null | undefined): number | null {
  if (!d) return null
  return Math.floor((Date.now() - new Date(d).getTime()) / 86400000)
}

function DaysChip({ status, days }: { status: string; days: number }) {
  if (status === 'expired')
    return <span className="inline-flex items-center gap-1.5 px-3 py-1 rounded-md text-xs font-semibold bg-slate-100 text-slate-500 border border-slate-200">หมดอายุ</span>
  if (days <= 30)
    return <span className="inline-flex items-center gap-1.5 px-3 py-1 rounded-md text-xs font-semibold bg-red-50 text-red-700 border border-red-200">วิกฤต · {days} วัน</span>
  if (days <= 90)
    return <span className="inline-flex items-center gap-1.5 px-3 py-1 rounded-md text-xs font-semibold bg-amber-50 text-amber-700 border border-amber-200">ใกล้หมด · {days} วัน</span>
  return <span className="inline-flex items-center gap-1.5 px-3 py-1 rounded-md text-xs font-semibold bg-emerald-50 text-emerald-700 border border-emerald-200">ใช้งานได้ · {days.toLocaleString()} วัน</span>
}

const PRODUCT_META: Record<string, { label: string; cls: string }> = {
  sena:    { label: 'SENA',    cls: 'bg-blue-50 text-blue-700 border-blue-200' },
  livnex:  { label: 'LivNex',  cls: 'bg-emerald-50 text-emerald-700 border-emerald-200' },
  rentnex: { label: 'RentNex', cls: 'bg-orange-50 text-orange-700 border-orange-200' },
}

const WARRANTY_TYPE_CATEGORY: Record<string, string> = {
  STRUCTURE:         'โครงสร้าง',
  ARCHITECTURE_DECO: 'งานตกแต่ง',
  EQUIPMENT_FIXTURE: 'ส่วนควบ',
  COMMON_EQUIPMENT:  'อุปกรณ์ส่วนกลาง',
}

const inputCls = "w-full border border-slate-200 rounded-lg px-3 py-2.5 text-sm focus:outline-none focus:ring-2 focus:ring-blue-500 transition-shadow text-slate-900 bg-white"

// ── SVG Icons ──────────────────────────────────────────────────
const IconChevronLeft = () => (
  <svg className="w-4 h-4" fill="none" stroke="currentColor" strokeWidth={2} viewBox="0 0 24 24">
    <path strokeLinecap="round" strokeLinejoin="round" d="M15 19l-7-7 7-7" />
  </svg>
)
const IconBuilding = () => (
  <svg className="w-4 h-4" fill="none" stroke="currentColor" strokeWidth={1.8} viewBox="0 0 24 24">
    <path strokeLinecap="round" strokeLinejoin="round" d="M3 21h18M9 21V7l7-4v18M9 7H5v14" />
    <path strokeLinecap="round" strokeLinejoin="round" d="M13 10h2m-2 4h2m-2 4h2" />
  </svg>
)
const IconShield = () => (
  <svg className="w-4 h-4" fill="none" stroke="currentColor" strokeWidth={1.8} viewBox="0 0 24 24">
    <path strokeLinecap="round" strokeLinejoin="round" d="M12 3l7.5 3.5v5c0 4.5-3 8.5-7.5 10C7 19.5 4 15.5 4 11.5v-5L12 3z" />
    <path strokeLinecap="round" strokeLinejoin="round" d="M9 12l2 2 4-4" />
  </svg>
)
const IconClock = () => (
  <svg className="w-4 h-4" fill="none" stroke="currentColor" strokeWidth={1.8} viewBox="0 0 24 24">
    <circle cx="12" cy="12" r="9" />
    <path strokeLinecap="round" strokeLinejoin="round" d="M12 7v5l3 3" />
  </svg>
)
const IconPencil = () => (
  <svg className="w-3.5 h-3.5" fill="none" stroke="currentColor" strokeWidth={2} viewBox="0 0 24 24">
    <path strokeLinecap="round" strokeLinejoin="round" d="M15.232 5.232l3.536 3.536M9 13l6.586-6.586a2 2 0 012.828 2.828L11.828 15.828a2 2 0 01-1.414.586H8v-2.414a2 2 0 01.586-1.414z" />
  </svg>
)

// ── Info Row Component ─────────────────────────────────────────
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

// ══════════════════════════════════════════════════════════════
// MAIN COMPONENT
// ══════════════════════════════════════════════════════════════
export default function UnitDetail() {
  const { unitId } = useParams<{ unitId: string }>()
  const navigate = useNavigate()

  const [unit, setUnit]           = useState<UnitInfo | null>(null)
  const [coverages, setCoverages] = useState<Coverage[]>([])
  const [extensions, setExtensions] = useState<Extension[]>([])
  const [loading, setLoading]     = useState(true)
  const [repairTree, setRepairTree] = useState<RepairItemsResp | null>(null)
  const [expandedWt, setExpandedWt] = useState<Record<string, boolean>>({})
  const [pvModal, setPvModal] = useState(false)
  const [pvRules, setPvRules] = useState<PvRule[]>([])
  const [pvLoading, setPvLoading] = useState(false)

  const openPvModal = useCallback(async () => {
    if (!unit?.warranty_versions?.id) return
    setPvModal(true)
    setPvLoading(true)
    const { data } = await supabase
      .from('warranty_policy_rules')
      .select('id, duration_value, duration_unit, warranty_types(code, name_th, name_en), base_date_types(name_th, name_en)')
      .eq('warranty_version_id', unit.warranty_versions.id)
      .eq('is_active', true)
    setPvRules((data ?? []) as unknown as PvRule[])
    setPvLoading(false)
  }, [unit?.warranty_versions?.id])

  // ── Edit modal (unified: edit + extension log) ───────────────
  const [editModal, setEditModal]     = useState(false)
  const [editTarget, setEditTarget]   = useState<Coverage | null>(null)
  const [editForm, setEditForm]       = useState({
    expiry_date: '',
    extended_expiry_date: '',
    notes: '',
    log_extension: false,
    extension_type: 'extension' as string,
    reason: '',
    approved_by: '',
  })
  const [editSaving, setEditSaving]   = useState(false)
  const [editError, setEditError]     = useState('')

  // ── File attachment for edit modal ───────────────────────────
  const [attachFile, setAttachFile]   = useState<File | null>(null)
  const [attachUploading, setAttachUploading] = useState(false)
  const [attachUrl, setAttachUrl]     = useState<string | null>(null)

  // ── Extension Request modal (workflow: pending → approve/reject) ─────
  const API = import.meta.env.VITE_API_URL ?? 'http://localhost:8001'
  const [reqModal, setReqModal]       = useState(false)
  const [reqTarget, setReqTarget]     = useState<Coverage | null>(null)
  const [reqForm, setReqForm]         = useState({
    new_expiry_date: '',
    reason: '',
    requested_by_name: '',
    requested_by_email: '',
  })
  const [reqSaving, setReqSaving]     = useState(false)
  const [reqError, setReqError]       = useState('')
  const [reqSuccess, setReqSuccess]   = useState(false)

  // ── Add coverage modal ───────────────────────────────────────
  const [addModal, setAddModal]       = useState(false)
  const [warrantyTypes, setWarrantyTypes] = useState<{ id: string; name_th: string; code: string }[]>([])
  const [addForm, setAddForm]         = useState({ warranty_type_id: '', base_date: '', expiry_date: '', notes: '' })
  const [addSaving, setAddSaving]     = useState(false)
  const [addError, setAddError]       = useState('')

  // ── Load ─────────────────────────────────────────────────────
  const load = useCallback(async () => {
    if (!unitId) return
    setLoading(true)
    const [{ data: unitData }, { data: covData }, { data: extData }] = await Promise.all([
      supabase.from('units')
        .select('*, projects(project_code, name_th, name_en, building_registration_date, address, property_types(name_th)), warranty_versions(id, version_code, name, description)')
        .eq('id', unitId).single(),
      supabase.from('v_unit_warranty_coverages')
        .select('*, warranty_types(id, name_th, name_en, code)')
        .eq('unit_id', unitId),
      supabase.from('warranty_extensions')
        .select('*, warranty_types(name_th, code)')
        .eq('unit_id', unitId)
        .order('created_at', { ascending: false }),
    ])
    setUnit(unitData as UnitInfo)
    const sorted = ((covData ?? []) as Coverage[]).sort(
      (a, b) => (a.warranty_types?.code ?? '').localeCompare(b.warranty_types?.code ?? '')
    )
    setCoverages(sorted)
    setExtensions((extData ?? []) as Extension[])

    // Load warranty types for add-coverage dropdown
    const { data: wtData } = await supabase
      .from('warranty_types')
      .select('id, name_th, code')
      .eq('is_active', true)
      .order('code')
    setWarrantyTypes((wtData ?? []) as { id: string; name_th: string; code: string }[])

    // Load repair items grouped by warranty type
    try {
      const res = await fetch(`${API}/units/${unitId}/repair-items`)
      if (res.ok) setRepairTree(await res.json() as RepairItemsResp)
      else setRepairTree(null)
    } catch { setRepairTree(null) }

    setLoading(false)
  }, [unitId, API])

  useEffect(() => { load() }, [load])

  // ── Open extension REQUEST modal ─────────────────────────────────────
  function openReq(cov: Coverage) {
    setReqTarget(cov)
    setReqForm({ new_expiry_date: '', reason: '', requested_by_name: '', requested_by_email: '' })
    setReqError(''); setReqSuccess(false); setReqModal(true)
  }

  // ── Submit extension request ──────────────────────────────────────────
  async function handleReqSave() {
    if (!reqTarget || !unitId) return
    if (!reqForm.new_expiry_date) { setReqError('กรุณาระบุวันหมดอายุใหม่'); return }
    if (!reqForm.reason.trim()) { setReqError('กรุณาระบุเหตุผล'); return }
    setReqSaving(true); setReqError('')
    try {
      const body = {
        unit_id:              unitId,
        warranty_type_id:     reqTarget.warranty_type_id,
        original_expiry_date: reqTarget.effective_expiry ?? reqTarget.expiry_date,
        new_expiry_date:      reqForm.new_expiry_date,
        reason:               reqForm.reason.trim(),
        requested_by_name:    reqForm.requested_by_name.trim() || null,
        requested_by_email:   reqForm.requested_by_email.trim() || null,
      }
      const res = await fetch(`${API}/warranty-extensions`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(body),
      })
      if (!res.ok) {
        const err = await res.json().catch(() => ({}))
        throw new Error(err.detail ?? 'เกิดข้อผิดพลาด')
      }
      setReqSuccess(true)
      await load()
    } catch (e: unknown) { setReqError(e instanceof Error ? e.message : 'เกิดข้อผิดพลาด') }
    finally { setReqSaving(false) }
  }

  // ── Open add coverage modal ───────────────────────────────────
  function openAdd() {
    setAddForm({ warranty_type_id: '', base_date: '', expiry_date: '', notes: '' })
    setAddError('')
    setAddModal(true)
  }

  // ── Save new coverage ─────────────────────────────────────────
  async function handleAddSave() {
    if (!unitId) return
    if (!addForm.warranty_type_id) { setAddError('กรุณาเลือกประเภทประกัน'); return }
    if (!addForm.base_date) { setAddError('กรุณาระบุวันเริ่มนับ'); return }
    if (!addForm.expiry_date) { setAddError('กรุณาระบุวันหมดอายุ'); return }
    setAddSaving(true); setAddError('')
    try {
      const { error: insErr } = await supabase.from('unit_warranty_coverages').insert({
        unit_id: unitId,
        warranty_type_id: addForm.warranty_type_id,
        base_date: addForm.base_date,
        expiry_date: addForm.expiry_date,
        notes: addForm.notes.trim() || null,
      })
      if (insErr) throw insErr
      setAddModal(false)
      await load()
    } catch (e: unknown) {
      setAddError(e instanceof Error ? e.message : 'เกิดข้อผิดพลาด')
    } finally { setAddSaving(false) }
  }

  // ── Open edit modal ───────────────────────────────────────────
  function openEdit(cov: Coverage) {
    setEditTarget(cov)
    setEditForm({
      expiry_date: cov.expiry_date ?? '',
      extended_expiry_date: cov.extended_expiry_date ?? '',
      notes: cov.notes ?? '',
      log_extension: false,
      extension_type: 'extension',
      reason: '',
      approved_by: '',
    })
    setAttachFile(null)
    setAttachUrl(null)
    setEditError('')
    setEditModal(true)
  }

  // ── Upload file to Supabase storage ──────────────────────────
  async function uploadAttachment(file: File): Promise<string> {
    const ext = file.name.split('.').pop()
    const path = `warranty-edits/${unitId}/${Date.now()}.${ext}`
    const { error: upErr } = await supabase.storage.from('warranty-docs').upload(path, file, { upsert: true })
    if (upErr) throw new Error(`อัปโหลดไฟล์ไม่สำเร็จ: ${upErr.message}`)
    const { data: urlData } = supabase.storage.from('warranty-docs').getPublicUrl(path)
    return urlData.publicUrl
  }

  // ── Save unified edit ─────────────────────────────────────────
  async function handleEditSave() {
    if (!editTarget || !unitId) return
    if (!attachFile && !attachUrl) {
      setEditError('กรุณาแนบไฟล์หลักฐาน (เอกสาร/รูปภาพ) ก่อนบันทึก'); return
    }
    if (editForm.log_extension && !editForm.reason.trim()) {
      setEditError('กรุณาระบุเหตุผลการขยาย'); return
    }
    if (editForm.log_extension && !editForm.extended_expiry_date) {
      setEditError('กรุณาระบุวันหมดอายุหลังขยาย'); return
    }
    setEditSaving(true); setEditError('')
    try {
      let finalAttachUrl = attachUrl
      if (attachFile) {
        setAttachUploading(true)
        finalAttachUrl = await uploadAttachment(attachFile)
        setAttachUploading(false)
      }
      // 1. Update coverage dates
      const { error: covErr } = await supabase.from('unit_warranty_coverages').update({
        expiry_date: editForm.expiry_date || null,
        extended_expiry_date: editForm.extended_expiry_date || null,
        notes: editForm.notes.trim() || null,
        attachment_url: finalAttachUrl,
        updated_at: new Date().toISOString(),
      }).eq('id', editTarget.id)
      if (covErr) throw covErr

      // 2. Optionally log extension record
      if (editForm.log_extension) {
        const { error: extErr } = await supabase.from('warranty_extensions').insert({
          unit_id: unitId,
          warranty_type_id: editTarget.warranty_type_id,
          extension_type: 'extension',
          original_expiry_date: editTarget.extended_expiry_date ?? editTarget.expiry_date,
          new_expiry_date: editForm.extended_expiry_date || null,
          reason: editForm.reason.trim(),
          status: 'approved',
          approved_by: editForm.approved_by.trim() || null,
          approved_at: new Date().toISOString(),
        })
        if (extErr) throw extErr
      }

      setEditModal(false)
      await load()
    } catch (e: unknown) {
      setEditError(e instanceof Error ? e.message : 'เกิดข้อผิดพลาด')
    } finally { setEditSaving(false) }
  }

  // ── Loading ───────────────────────────────────────────────────
  if (loading) return (
    <div className="flex items-center justify-center h-64">
      <div className="flex flex-col items-center gap-3">
        <div className="w-7 h-7 border-2 border-blue-500 border-t-transparent rounded-full animate-spin" />
        <p className="text-slate-400 text-sm">กำลังโหลดข้อมูลยูนิต...</p>
      </div>
    </div>
  )

  if (!unit) return (
    <div className="flex items-center justify-center h-64">
      <p className="text-slate-400 text-sm">ไม่พบข้อมูลยูนิต</p>
    </div>
  )

  const product = PRODUCT_META[unit.sale_type] ?? PRODUCT_META.sena
  const transferDays = daysSince(unit.transfer_date)
  const regDays      = daysSince(unit.projects?.building_registration_date)

  // ══════════════════════════════════════════════════════════════
  // RENDER
  // ══════════════════════════════════════════════════════════════
  return (
    <div className="space-y-5 w-full">

      {/* Back button */}
      <button
        onClick={() => navigate('/warranty')}
        className="inline-flex items-center gap-1.5 text-sm font-medium text-slate-500 hover:text-slate-800 transition-colors"
      >
        <IconChevronLeft />
        กลับรายการประกันห้อง
      </button>

      {/* ── Unit header ── */}
      <div className="bg-white rounded-xl border border-slate-200 shadow-sm overflow-hidden">
        <div className="px-6 py-4 border-b border-slate-100 flex items-center justify-between">
          <div className="flex items-center gap-2.5">
            <div className="text-slate-400"><IconBuilding /></div>
            <h2 className="text-base font-semibold text-slate-800 tracking-tight">ข้อมูลยูนิต</h2>
          </div>
          <span className={`inline-flex items-center px-2.5 py-1 rounded-md text-xs font-semibold border ${product.cls}`}>
            {product.label}
          </span>
        </div>

        <div className="px-6 py-2 grid grid-cols-1 md:grid-cols-2 gap-x-12">
          {/* Left column */}
          <table className="text-sm">
            <tbody>
              <InfoRow label="ชื่อโครงการ (ไทย)"     value={unit.projects?.name_th} />
              <InfoRow label="ชื่อโครงการ (EN)"       value={unit.projects?.name_en} />
              <InfoRow label="Project ID"               value={<span className="font-mono font-bold text-blue-700">{unit.projects?.project_code}</span>} />
              <InfoRow label="ประเภทโครงการ"           value={unit.projects?.property_types?.name_th} />
              <InfoRow label="บ้านเลขที่"              value={unit.house_number} />
              <InfoRow label="เลขที่ Unit / แปลง"     value={<span className="font-mono font-bold">{unit.unit_number}</span>} />
            </tbody>
          </table>

          {/* Right column */}
          <table className="text-sm">
            <tbody>
              <InfoRow label="ชื่อเจ้าของ / ผู้เช่า"  value={unit.owner_name} />
              <InfoRow label="เบอร์ติดต่อ"             value={unit.owner_contact} mono />
              <InfoRow
                label="Warranty Version"
                value={unit.warranty_versions ? (
                  <div className="flex items-center gap-2">
                    <span className="font-mono">{unit.warranty_versions.version_code}</span>
                    <button
                      onClick={openPvModal}
                      className="text-xs px-2 py-0.5 rounded-md text-indigo-600 bg-indigo-50 hover:bg-indigo-100 border border-indigo-200 transition-colors"
                    >ดูรายละเอียด</button>
                  </div>
                ) : null}
              />
              <InfoRow
                label="วันโอนกรรมสิทธิ์"
                value={unit.transfer_date
                  ? <>{formatDate(unit.transfer_date)} {transferDays !== null && <span className="ml-2 text-xs text-slate-400">ผ่านมา {transferDays.toLocaleString()} วัน</span>}</>
                  : null}
              />
              <InfoRow
                label="วันจดทะเบียนอาคารชุด"
                value={unit.projects?.building_registration_date
                  ? <>{formatDate(unit.projects.building_registration_date)} {regDays !== null && <span className="ml-2 text-xs text-slate-400">ผ่านมา {regDays.toLocaleString()} วัน</span>}</>
                  : null}
              />
              {unit.move_in_date && <InfoRow label="วันเข้าอยู่"       value={formatDate(unit.move_in_date)} />}
              {unit.lease_start_date && <InfoRow label="วันเริ่มสัญญาเช่า" value={formatDate(unit.lease_start_date)} />}
            </tbody>
          </table>
        </div>

        {unit.projects?.address && (
          <div className="px-6 py-3 border-t border-slate-50 bg-slate-50/50">
            <span className="text-xs text-slate-400 mr-2">ที่อยู่โครงการ</span>
            <span className="text-xs text-slate-600">{unit.projects.address}</span>
          </div>
        )}
      </div>

      {/* ── Warranty Coverages ── */}
      <div className="bg-white rounded-xl border border-slate-200 shadow-sm overflow-hidden">
        <div className="px-6 py-4 border-b border-slate-100 flex items-center justify-between">
          <div className="flex items-center gap-2.5">
            <div className="text-slate-400"><IconShield /></div>
            <div>
              <h2 className="text-base font-semibold text-slate-800 tracking-tight">รายการประกัน</h2>
              <p className="text-xs text-slate-400 mt-0.5">{coverages.length} ประเภทประกัน</p>
            </div>
          </div>
        </div>

        <div className="overflow-x-auto">
          <table className="w-full">
            <thead className="bg-slate-50 border-b border-slate-200">
              <tr className="text-slate-500 text-[11px] font-semibold uppercase tracking-widest">
                <th className="text-left px-5 py-3.5">ประเภทประกัน</th>
                <th className="text-left px-5 py-3.5">หมวดประกัน</th>
                <th className="text-left px-5 py-3.5">วันเริ่มนับ</th>
                <th className="text-left px-5 py-3.5">วันหมด (ตามสัญญา)</th>
                <th className="text-left px-5 py-3.5">วันหมดจริง</th>
                <th className="text-left px-5 py-3.5">สถานะ</th>
                <th className="px-5 py-3.5 w-24"></th>
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-100">
              {coverages.length === 0 && (
                <tr>
                  <td colSpan={7} className="text-center py-12 text-slate-300 text-sm">
                    ยังไม่มีข้อมูลประกัน
                  </td>
                </tr>
              )}
              {coverages.map(cov => (
                  <tr key={cov.id} className="hover:bg-slate-50/60 transition-colors">
                    <td className="px-5 py-4">
                      <div className="font-semibold text-slate-800 text-sm">{cov.warranty_types?.name_th ?? '—'}</div>
                      <div className="text-[10px] text-slate-400 font-mono mt-0.5">{cov.warranty_types?.code}</div>
                      {cov.notes && <div className="text-xs text-slate-400 mt-1 italic">{cov.notes}</div>}
                    </td>
                    <td className="px-5 py-4">
                      <span className="inline-flex px-2 py-0.5 rounded text-xs font-medium bg-slate-100 text-slate-600">
                        {cov.warranty_types?.code ? (WARRANTY_TYPE_CATEGORY[cov.warranty_types.code] ?? cov.warranty_types.code) : '—'}
                      </span>
                    </td>
                    <td className="px-5 py-4 font-mono text-sm text-slate-600">{formatDate(cov.base_date)}</td>
                    <td className="px-5 py-4 font-mono text-sm text-slate-600">{formatDate(cov.expiry_date)}</td>
                    <td className="px-5 py-4">
                      <span className="font-mono text-sm font-semibold text-slate-800">{formatDate(cov.effective_expiry)}</span>
                      {cov.extended_expiry_date && (
                        <div className="text-[10px] text-blue-600 mt-0.5 font-medium">มีการขยาย</div>
                      )}
                    </td>
                    <td className="px-5 py-4">
                      <DaysChip status={cov.warranty_status} days={cov.days_remaining} />
                    </td>
                    <td className="px-5 py-4">
                      <div className="flex items-center gap-1.5">
                        <button
                          onClick={() => openReq(cov)}
                          className="inline-flex items-center gap-1.5 px-3 py-1.5 text-xs font-semibold text-blue-700 bg-blue-50 hover:bg-blue-100 border border-blue-200 rounded-lg transition-colors whitespace-nowrap"
                        >
                          📌 ขอขยาย
                        </button>
                        <button
                          onClick={() => openEdit(cov)}
                          className="inline-flex items-center gap-1.5 px-3 py-1.5 text-xs font-semibold text-slate-600 bg-white border border-slate-200 hover:border-slate-300 hover:bg-slate-50 rounded-lg transition-colors"
                        >
                          <IconPencil />
                          แก้ไข
                        </button>
                      </div>
                    </td>
                  </tr>
              ))}
            </tbody>
          </table>
        </div>
      </div>

      {/* ── Repair Categories (หมวดหมู่แจ้งซ่อมของห้องนี้) ── */}
      {repairTree && (
        <div className="bg-white rounded-xl border border-slate-200 shadow-sm overflow-hidden">
          <div className="px-6 py-4 border-b border-slate-100 flex items-center justify-between">
            <div className="flex items-center gap-2.5">
              <div className="text-slate-400">
                <svg className="w-4 h-4" fill="none" stroke="currentColor" strokeWidth={1.8} viewBox="0 0 24 24">
                  <path strokeLinecap="round" strokeLinejoin="round" d="M4 6h16M4 10h16M4 14h8M4 18h5" />
                </svg>
              </div>
              <div>
                <h2 className="text-base font-semibold text-slate-800 tracking-tight">รายการแจ้งซ่อมของบ้าน/ห้องนี้</h2>
                <p className="text-xs text-slate-400 mt-0.5">
                  {repairTree.total_warranty_types} ประเภทประกัน · {repairTree.total_repair_items} รายการซ่อม ·
                  <span className="ml-1 font-mono text-blue-600">{repairTree.warranty_version_code}</span>
                </p>
              </div>
            </div>
          </div>
          <div className="divide-y divide-slate-100">
            {repairTree.data.length === 0 && (
              <p className="text-center py-12 text-slate-300 text-sm">ยังไม่มีรายการซ่อมสำหรับห้อง/บ้านนี้</p>
            )}
            {repairTree.data.map(wt => {
              const opened = expandedWt[wt.warranty_type_id] ?? false
              return (
                <div key={wt.warranty_type_id}>
                  <button
                    type="button"
                    onClick={() => setExpandedWt(p => ({ ...p, [wt.warranty_type_id]: !opened }))}
                    className="w-full px-6 py-3.5 flex items-center gap-3 hover:bg-slate-50/80 transition-colors text-left"
                  >
                    <span className="inline-flex items-center px-2 py-0.5 rounded-md text-[10px] font-mono font-semibold bg-violet-50 text-violet-700 border border-violet-200">
                      {wt.warranty_type_code}
                    </span>
                    <span className="font-semibold text-slate-800 flex-1">{wt.warranty_type_name}</span>
                    <span className="text-xs text-slate-400">{wt.repair_items.length} รายการ</span>
                    <svg className={`w-4 h-4 text-slate-400 transition-transform ${opened ? 'rotate-180' : ''}`} fill="none" stroke="currentColor" strokeWidth={2} viewBox="0 0 24 24">
                      <path strokeLinecap="round" strokeLinejoin="round" d="M19 9l-7 7-7-7" />
                    </svg>
                  </button>
                  {opened && wt.repair_items.length === 0 && (
                    <p className="px-12 py-3 text-xs text-slate-300 italic bg-slate-50/60">ไม่มีรายการซ่อมที่ผูกกับประเภทประกันนี้</p>
                  )}
                  {opened && wt.repair_items.length > 0 && (
                    <div className="bg-slate-50/40 border-t border-slate-100">
                      <table className="w-full text-sm">
                        <thead className="text-[11px] font-semibold uppercase tracking-wider text-slate-400">
                          <tr>
                            <th className="text-left pl-12 py-2.5">รายการซ่อม</th>
                          </tr>
                        </thead>
                        <tbody>
                          {wt.repair_items.map(ri => (
                            <tr key={ri.repair_item_id} className="border-t border-slate-100">
                              <td className="pl-12 py-2.5 text-slate-700">{ri.repair_item_name}</td>
                            </tr>
                          ))}
                        </tbody>
                      </table>
                    </div>
                  )}
                </div>
              )
            })}
          </div>
        </div>
      )}

      {/* ── Extension History ── */}
      <div className="bg-white rounded-xl border border-slate-200 shadow-sm overflow-hidden">
        <div className="px-6 py-4 border-b border-slate-100 flex items-center gap-2.5">
          <div className="text-slate-400"><IconClock /></div>
          <div>
            <h2 className="text-base font-semibold text-slate-800 tracking-tight">ประวัติการขยายประกัน</h2>
            <p className="text-xs text-slate-400 mt-0.5">{extensions.length} รายการ</p>
          </div>
        </div>

        {extensions.length === 0 ? (
          <div className="px-6 py-10 text-center text-slate-300 text-sm">ยังไม่มีประวัติการขยายประกัน</div>
        ) : (
          <div className="divide-y divide-slate-100">
            {/* Pending requests first */}
            {extensions.filter(e => e.status === 'pending').length > 0 && (
              <div className="px-6 py-3 bg-amber-50 border-b border-amber-100">
                <p className="text-xs font-semibold text-amber-700">⏳ คำขอที่รออนุมัติ {extensions.filter(e => e.status === 'pending').length} รายการ — รอผลตอบรับจากผู้อนุมัติทางอีเมล</p>
              </div>
            )}
            {extensions.map(ext => (
              <div key={ext.id} className="px-6 py-4 hover:bg-slate-50/50 transition-colors">
                <div className="flex items-center justify-between gap-4 mb-2">
                  <div className="flex items-center gap-2 flex-wrap">
                    <span className="px-2.5 py-0.5 rounded text-xs font-semibold border bg-blue-50 text-blue-700 border-blue-200">
                      ขยายประกัน
                    </span>
                    <span className="text-sm font-medium text-slate-700">
                      {ext.warranty_types?.name_th ?? 'ทุกประเภท'}
                    </span>
                    <span className={`px-2.5 py-0.5 rounded text-[10px] font-semibold border ${
                      ext.status === 'approved'
                        ? 'bg-emerald-50 text-emerald-700 border-emerald-200'
                        : ext.status === 'pending'
                        ? 'bg-amber-50 text-amber-700 border-amber-200 animate-pulse'
                        : ext.status === 'rejected'
                        ? 'bg-red-50 text-red-600 border-red-200'
                        : 'bg-slate-50 text-slate-500 border-slate-200'
                    }`}>
                      {ext.status === 'approved' ? '✅ อนุมัติแล้ว'
                        : ext.status === 'pending' ? '⏳ รออนุมัติ'
                        : ext.status === 'rejected' ? '❌ ปฏิเสธ'
                        : ext.status}
                    </span>
                  </div>
                  <span className="text-xs text-slate-400 font-mono shrink-0">{formatDate(ext.created_at)}</span>
                </div>

                <div className="grid grid-cols-3 gap-6 text-sm mt-2">
                  <div>
                    <p className="text-[10px] text-slate-400 mb-0.5 uppercase tracking-wide">วันหมดเดิม</p>
                    <p className="font-mono text-slate-700">{formatDate(ext.original_expiry_date)}</p>
                  </div>
                  {ext.new_expiry_date && (
                    <div>
                      <p className="text-[10px] text-slate-400 mb-0.5 uppercase tracking-wide">วันหมดใหม่</p>
                      <p className="font-mono font-semibold text-emerald-700">{formatDate(ext.new_expiry_date)}</p>
                    </div>
                  )}
                  <div>
                    <p className="text-[10px] text-slate-400 mb-0.5 uppercase tracking-wide">เหตุผล</p>
                    <p className="text-slate-600">{ext.reason}</p>
                  </div>
                </div>

                {ext.approved_by && (
                  <p className="mt-2 text-[11px] text-slate-400">อนุมัติโดย: {ext.approved_by}</p>
                )}
              </div>
            ))}
          </div>
        )}
      </div>

      {/* ── Edit Modal ── */}
      <Modal open={editModal} title="แก้ไขข้อมูลประกัน" onClose={() => setEditModal(false)}>
        <div className="space-y-5">

          {/* Target info */}
          {editTarget && (
            <div className="bg-slate-50 border border-slate-200 rounded-lg p-3.5">
              <div className="flex items-center gap-2 mb-1">
                <span className="text-xs font-semibold text-slate-800">{editTarget.warranty_types?.name_th}</span>
                <span className="text-[10px] font-mono text-slate-400">{editTarget.warranty_types?.code}</span>
              </div>
              <div className="flex gap-4 text-xs text-slate-500">
                <span>วันหมดปัจจุบัน: <span className="font-mono text-slate-700">{formatDate(editTarget.effective_expiry)}</span></span>
              </div>
            </div>
          )}

          {editError && (
            <div className="bg-red-50 border border-red-200 text-red-600 text-sm px-4 py-3 rounded-lg">{editError}</div>
          )}

          {/* Date fields */}
          <div className="grid grid-cols-2 gap-4">
            <div>
              <label className="block text-xs font-semibold text-slate-500 uppercase tracking-wide mb-1.5">วันหมดอายุ (ตามสัญญา)</label>
              <input type="date" className={inputCls} value={editForm.expiry_date}
                onChange={e => setEditForm(f => ({ ...f, expiry_date: e.target.value }))} />
            </div>
            <div>
              <label className="block text-xs font-semibold text-slate-500 uppercase tracking-wide mb-1.5">วันหมดอายุ (หลังขยาย)</label>
              <input type="date" className={inputCls} value={editForm.extended_expiry_date}
                onChange={e => setEditForm(f => ({ ...f, extended_expiry_date: e.target.value }))} />
              <p className="text-[10px] text-slate-400 mt-1">เว้นว่างถ้าไม่มีการขยาย</p>
            </div>
          </div>

          <div>
            <label className="block text-xs font-semibold text-slate-500 uppercase tracking-wide mb-1.5">หมายเหตุ</label>
            <input className={inputCls} value={editForm.notes}
              onChange={e => setEditForm(f => ({ ...f, notes: e.target.value }))}
              placeholder="หมายเหตุเพิ่มเติม (ถ้ามี)" />
          </div>

          {/* File attachment */}
          <div>
            <label className="block text-xs font-semibold text-slate-500 uppercase tracking-wide mb-1.5">
              แนบไฟล์หลักฐาน <span className="text-red-400">*</span>
            </label>
            {(attachFile || attachUrl) ? (
              <div className="flex items-center gap-2 bg-emerald-50 border border-emerald-200 rounded-lg px-3 py-2">
                <span className="text-emerald-700 text-xs font-medium flex-1 truncate">
                  📎 {attachFile?.name ?? 'ไฟล์ที่แนบแล้ว'}
                </span>
                <button
                  type="button"
                  onClick={() => { setAttachFile(null); setAttachUrl(null) }}
                  className="text-slate-400 hover:text-red-500 text-xs font-medium"
                >ลบ</button>
              </div>
            ) : (
              <input
                type="file"
                accept="image/*,.pdf,.doc,.docx"
                onChange={e => { const f = e.target.files?.[0]; if (f) setAttachFile(f) }}
                className="w-full text-sm file:mr-3 file:py-1.5 file:px-3 file:rounded-lg file:border-0 file:bg-blue-50 file:text-blue-700 file:font-semibold hover:file:bg-blue-100 cursor-pointer"
              />
            )}
            <p className="text-[10px] text-slate-400 mt-1">รองรับ PDF, Word, รูปภาพ — กรุณาแนบไฟล์ทุกครั้งที่แก้ไข</p>
          </div>

          {/* Toggle: log extension */}
          <div className="border-t border-slate-100 pt-4">
            <label className="flex items-center gap-2.5 cursor-pointer">
              <input
                type="checkbox"
                checked={editForm.log_extension}
                onChange={e => setEditForm(f => ({ ...f, log_extension: e.target.checked }))}
                className="w-4 h-4 rounded border-slate-300 text-blue-600 focus:ring-blue-500"
              />
              <span className="text-sm font-medium text-slate-700">บันทึกรายการขยายประกันด้วย</span>
            </label>
          </div>

          {editForm.log_extension && (
            <div className="space-y-4 bg-slate-50 rounded-lg p-4 border border-slate-200">
              <div className="flex items-center gap-2 px-3 py-2 bg-blue-50 border border-blue-200 rounded-lg">
                <span className="text-xs font-semibold text-blue-700">ขยายประกัน</span>
                <span className="text-[10px] text-blue-500">— เลื่อนวันหมดอายุออกไป</span>
              </div>

              <div>
                <label className="block text-xs font-semibold text-slate-500 uppercase tracking-wide mb-1.5">
                  เหตุผล <span className="text-red-400">*</span>
                </label>
                <textarea rows={2} className={inputCls + ' resize-none'} value={editForm.reason}
                  onChange={e => setEditForm(f => ({ ...f, reason: e.target.value }))}
                  placeholder="ระบุเหตุผลการขยายประกัน" />
              </div>

              <div>
                <label className="block text-xs font-semibold text-slate-500 uppercase tracking-wide mb-1.5">อนุมัติโดย</label>
                <input className={inputCls} value={editForm.approved_by}
                  onChange={e => setEditForm(f => ({ ...f, approved_by: e.target.value }))}
                  placeholder="ชื่อผู้อนุมัติ" />
              </div>
            </div>
          )}

          <div className="flex gap-3 justify-end pt-2 border-t border-slate-100">
            <button onClick={() => setEditModal(false)}
              className="px-5 py-2.5 text-sm font-semibold text-slate-600 bg-slate-100 hover:bg-slate-200 rounded-lg transition-colors">
              ยกเลิก
            </button>
            <button onClick={handleEditSave} disabled={editSaving}
              className="inline-flex items-center gap-2 px-5 py-2.5 text-sm font-semibold text-white bg-blue-600 hover:bg-blue-700 disabled:opacity-50 rounded-lg transition-colors">
              {editSaving ? (
                <><div className="w-4 h-4 border-2 border-white/30 border-t-white rounded-full animate-spin" />กำลังบันทึก...</>
              ) : 'บันทึก'}
            </button>
          </div>
        </div>
      </Modal>

      {/* ── Add Coverage Modal ── */}
      <Modal open={addModal} title="เพิ่มรายการประกัน" onClose={() => setAddModal(false)}>
        <div className="space-y-4">
          {addError && (
            <div className="bg-red-50 border border-red-200 text-red-600 text-sm px-4 py-3 rounded-lg">{addError}</div>
          )}

          <div>
            <label className="block text-xs font-semibold text-slate-500 uppercase tracking-wide mb-1.5">
              ประเภทประกัน <span className="text-red-400">*</span>
            </label>
            <select
              className={inputCls}
              value={addForm.warranty_type_id}
              onChange={e => setAddForm(f => ({ ...f, warranty_type_id: e.target.value }))}
            >
              <option value="">— เลือกประเภทประกัน —</option>
              {warrantyTypes
                .filter(wt => !coverages.some(c => c.warranty_type_id === wt.id))
                .map(wt => (
                  <option key={wt.id} value={wt.id}>
                    {wt.name_th} ({wt.code})
                  </option>
                ))}
            </select>
            {warrantyTypes.filter(wt => !coverages.some(c => c.warranty_type_id === wt.id)).length === 0 && (
              <p className="text-[11px] text-amber-600 mt-1.5">⚠ ประเภทประกันทั้งหมดถูกเพิ่มแล้ว</p>
            )}
          </div>

          <div className="grid grid-cols-2 gap-4">
            <div>
              <label className="block text-xs font-semibold text-slate-500 uppercase tracking-wide mb-1.5">
                วันเริ่มนับ <span className="text-red-400">*</span>
              </label>
              <input
                type="date"
                className={inputCls}
                value={addForm.base_date}
                onChange={e => setAddForm(f => ({ ...f, base_date: e.target.value }))}
              />
            </div>
            <div>
              <label className="block text-xs font-semibold text-slate-500 uppercase tracking-wide mb-1.5">
                วันหมดอายุ <span className="text-red-400">*</span>
              </label>
              <input
                type="date"
                className={inputCls}
                value={addForm.expiry_date}
                onChange={e => setAddForm(f => ({ ...f, expiry_date: e.target.value }))}
              />
            </div>
          </div>

          <div>
            <label className="block text-xs font-semibold text-slate-500 uppercase tracking-wide mb-1.5">หมายเหตุ</label>
            <input
              className={inputCls}
              value={addForm.notes}
              onChange={e => setAddForm(f => ({ ...f, notes: e.target.value }))}
              placeholder="หมายเหตุ (ถ้ามี)"
            />
          </div>

          <div className="flex gap-3 justify-end pt-2 border-t border-slate-100">
            <button
              onClick={() => setAddModal(false)}
              className="px-5 py-2.5 text-sm font-semibold text-slate-600 bg-slate-100 hover:bg-slate-200 rounded-lg transition-colors"
            >
              ยกเลิก
            </button>
            <button
              onClick={handleAddSave}
              disabled={addSaving}
              className="inline-flex items-center gap-2 px-5 py-2.5 text-sm font-semibold text-white bg-blue-600 hover:bg-blue-700 disabled:opacity-50 rounded-lg transition-colors"
            >
              {addSaving
                ? <><div className="w-4 h-4 border-2 border-white/30 border-t-white rounded-full animate-spin" />กำลังบันทึก...</>
                : 'บันทึก'}
            </button>
          </div>
        </div>
      </Modal>

      {/* ── Extension REQUEST Modal (workflow: pending → approve/reject) ── */}
      <Modal open={reqModal} title="📋 ขอขยายระยะเวลาประกัน" onClose={() => { setReqModal(false); setReqSuccess(false) }}>
        <div className="space-y-4">
          {/* Target info */}
          {reqTarget && (
            <div className="bg-blue-50 border border-blue-200 rounded-xl p-4">
              <div className="flex items-center gap-2 mb-2">
                <span className="text-xs font-bold text-blue-800">{reqTarget.warranty_types?.name_th}</span>
                <span className="text-[10px] font-mono text-blue-400">{reqTarget.warranty_types?.code}</span>
              </div>
              <div className="flex gap-4 text-xs text-blue-700">
                <span>วันหมดปัจจุบัน: <span className="font-mono font-semibold">{formatDate(reqTarget.effective_expiry)}</span></span>
              </div>
              <p className="mt-2 text-[11px] text-blue-500">คำขอนี้จะถูกส่งไปยังผู้อนุมัติทางอีเมล — รอการอนุมัติก่อนมีผล</p>
            </div>
          )}

          {reqSuccess ? (
            <div className="bg-emerald-50 border border-emerald-200 rounded-xl p-5 text-center">
              <div className="text-3xl mb-2">✅</div>
              <p className="font-semibold text-emerald-700">ส่งคำขอเรียบร้อยแล้ว!</p>
              <p className="text-xs text-emerald-600 mt-1">ระบบส่งอีเมลแจ้งผู้อนุมัติแล้ว — รอการยืนยันทางอีเมล</p>
              <button onClick={() => { setReqModal(false); setReqSuccess(false) }}
                className="mt-4 px-6 py-2 bg-emerald-600 hover:bg-emerald-700 text-white text-sm font-semibold rounded-xl">
                ปิด
              </button>
            </div>
          ) : (
            <>
              {reqError && (
                <div className="bg-red-50 border border-red-200 text-red-600 text-sm px-4 py-3 rounded-xl">{reqError}</div>
              )}

              <div>
                <label className="block text-xs font-semibold text-slate-500 uppercase tracking-wide mb-1.5">
                  วันหมดอายุใหม่ <span className="text-red-400">*</span>
                </label>
                <input type="date" className={inputCls} value={reqForm.new_expiry_date}
                  onChange={e => setReqForm(f => ({ ...f, new_expiry_date: e.target.value }))} />
              </div>

              <div>
                <label className="block text-xs font-semibold text-slate-500 uppercase tracking-wide mb-1.5">
                  เหตุผลการขอขยาย <span className="text-red-400">*</span>
                </label>
                <textarea rows={3} className={inputCls + ' resize-none'} value={reqForm.reason}
                  onChange={e => setReqForm(f => ({ ...f, reason: e.target.value }))}
                  placeholder="อธิบายเหตุผลที่ต้องขยายระยะเวลาประกัน..." />
              </div>

              <div className="grid grid-cols-2 gap-3">
                <div>
                  <label className="block text-xs font-semibold text-slate-500 uppercase tracking-wide mb-1.5">ชื่อผู้ขอ</label>
                  <input className={inputCls} value={reqForm.requested_by_name}
                    onChange={e => setReqForm(f => ({ ...f, requested_by_name: e.target.value }))}
                    placeholder="ชื่อ-นามสกุล" />
                </div>
                <div>
                  <label className="block text-xs font-semibold text-slate-500 uppercase tracking-wide mb-1.5">อีเมลผู้ขอ (รับแจ้งผล)</label>
                  <input type="email" className={inputCls + ' font-mono'} value={reqForm.requested_by_email}
                    onChange={e => setReqForm(f => ({ ...f, requested_by_email: e.target.value }))}
                    placeholder="name@sena.co.th" />
                </div>
              </div>

              <div className="bg-amber-50 border border-amber-200 rounded-xl px-4 py-3 text-xs text-amber-700 flex items-start gap-2">
                <span className="shrink-0 mt-0.5">⚠️</span>
                <span>คำขอจะถูกส่งไปยัง<strong>ผู้อนุมัติ</strong>ทางอีเมล ผู้อนุมัติสามารถ<strong>อนุมัติหรือปฏิเสธ</strong>ผ่านลิงก์ในอีเมลได้เลย โดยไม่ต้อง Login</span>
              </div>

              <div className="flex gap-3 justify-end pt-2 border-t border-slate-100">
                <button onClick={() => setReqModal(false)}
                  className="px-5 py-2.5 text-sm font-semibold text-slate-600 bg-slate-100 hover:bg-slate-200 rounded-xl">
                  ยกเลิก
                </button>
                <button onClick={handleReqSave} disabled={reqSaving}
                  className="inline-flex items-center gap-2 px-5 py-2.5 text-sm font-semibold text-white bg-blue-600 hover:bg-blue-700 disabled:opacity-50 rounded-xl">
                  {reqSaving
                    ? <><div className="w-4 h-4 border-2 border-white/30 border-t-white rounded-full animate-spin" />กำลังส่ง...</>
                    : '📨 ส่งคำขอ'}
                </button>
              </div>
            </>
          )}
        </div>
      </Modal>

      {/* ── Warranty Version Detail Modal ── */}
      <Modal open={pvModal} title="รายละเอียด Warranty Version" onClose={() => setPvModal(false)}>
        <div className="space-y-4">
          {unit?.warranty_versions && (
            <div className="bg-slate-50 rounded-xl p-4 text-sm">
              <div className="flex items-center gap-2 mb-1">
                <span className="font-mono text-xs font-bold text-blue-700 bg-blue-50 px-2 py-0.5 rounded-md">
                  {unit.warranty_versions.version_code}
                </span>
                <span className="font-semibold text-slate-800">{unit.warranty_versions.name}</span>
              </div>
              {unit.warranty_versions.description && (
                <div className="text-xs text-slate-500 mt-1">{unit.warranty_versions.description}</div>
              )}
            </div>
          )}

          {pvLoading ? (
            <div className="flex items-center justify-center py-8">
              <div className="w-6 h-6 border-2 border-blue-500 border-t-transparent rounded-full animate-spin" />
            </div>
          ) : pvRules.length === 0 ? (
            <div className="text-center text-slate-400 text-sm py-6">ยังไม่มีประเภทประกันใน Version นี้</div>
          ) : (
            <div className="overflow-hidden rounded-xl border border-slate-200">
              <table className="w-full text-sm">
                <thead className="bg-slate-50 border-b border-slate-200 text-slate-500 text-xs">
                  <tr>
                    <th className="text-left px-4 py-2.5 font-semibold uppercase tracking-wide">หมวดประกัน</th>
                    <th className="text-left px-4 py-2.5 font-semibold uppercase tracking-wide">Duration</th>
                    <th className="text-left px-4 py-2.5 font-semibold uppercase tracking-wide">เริ่มนับจาก</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-slate-100">
                  {pvRules.map(r => (
                    <tr key={r.id}>
                      <td className="px-4 py-3">
                        <div className="flex items-center gap-2">
                          {r.warranty_types && (
                            <span className="font-mono text-[11px] text-slate-500 bg-slate-100 px-1.5 py-0.5 rounded">
                              {r.warranty_types.code}
                            </span>
                          )}
                          <span className="font-semibold text-slate-800">{r.warranty_types?.name_th ?? '—'}</span>
                        </div>
                      </td>
                      <td className="px-4 py-3 font-mono text-slate-700">
                        {r.duration_value} {r.duration_unit === 'year' ? 'ปี' : r.duration_unit === 'month' ? 'เดือน' : r.duration_unit === 'day' ? 'วัน' : r.duration_unit}
                      </td>
                      <td className="px-4 py-3 text-slate-600 text-xs">
                        {r.base_date_types?.name_th ?? r.base_date_types?.name_en ?? '—'}
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )}

          <div className="flex justify-end pt-2 border-t border-slate-100">
            <button
              onClick={() => setPvModal(false)}
              className="px-5 py-2.5 text-sm font-semibold text-slate-600 bg-slate-100 hover:bg-slate-200 rounded-xl"
            >ปิด</button>
          </div>
        </div>
      </Modal>
    </div>
  )
}
