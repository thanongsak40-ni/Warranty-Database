import { useEffect, useState, useCallback, useMemo } from 'react'
import { useNavigate } from 'react-router-dom'
import { supabase } from '../lib/supabase'
import SearchableSelect from '../components/SearchableSelect'
import Pagination from '../components/Pagination'
import EmptyState from '../components/EmptyState'

// ── Types ────────────────────────────────────────────────────────────────────
interface ProjectOption {
  id: string
  project_code: string
  name_th: string
}

interface UnitRow {
  id: string
  unit_number: string
  house_number: string | null
  sale_type: 'sena' | 'livnex' | 'rentnex'
  transfer_date: string | null
  move_in_date: string | null
  lease_start_date: string | null
  owner_name: string | null
  projects: {
    project_code: string
    name_th: string
    property_types?: { name_th: string } | null
  } | null
}

// ── Constants ────────────────────────────────────────────────────────────────
const PRODUCT_CLS: Record<string, string> = {
  sena:    'bg-slate-100 text-slate-700 border border-slate-200',
  livnex:  'bg-slate-100 text-slate-700 border border-slate-200',
  rentnex: 'bg-slate-100 text-slate-700 border border-slate-200',
}
const PRODUCT_LABELS: Record<string, string> = {
  sena: 'SENA', livnex: 'LivNex', rentnex: 'RentNex',
}

// ── Helpers ──────────────────────────────────────────────────────────────────
function formatDate(d: string | null) {
  if (!d) return '—'
  return new Date(d).toLocaleDateString('th-TH', { day: 'numeric', month: 'short', year: 'numeric' })
}

// ═══════════════════════════════════════════════════════════════════════════
// MAIN PAGE
// ═══════════════════════════════════════════════════════════════════════════
export default function Warranty() {
  const navigate = useNavigate()

  const [units, setUnits]                   = useState<UnitRow[]>([])
  const [projects, setProjects]             = useState<ProjectOption[]>([])
  const [filterProject, setFilterProject]   = useState('')
  const [filterProduct, setFilterProduct]   = useState('')
  const [search, setSearch]                 = useState('')
  const [loading, setLoading]               = useState(true)
  const [page, setPage]                     = useState(1)
  const [exporting, setExporting]           = useState(false)

  // ── Load projects → auto-select first ──────────────────────────────────
  useEffect(() => {
    supabase
      .from('projects')
      .select('id, project_code, name_th')
      .eq('is_active', true)
      .order('project_code')
      .then(({ data }) => {
        const projs = (data ?? []) as ProjectOption[]
        setProjects(projs)
      })
  }, [])

  // ── Load units ───────────────────────────────────────────────────────────
  const load = useCallback(async () => {
    setLoading(true)
    let query = supabase
      .from('units')
      .select('id, unit_number, house_number, sale_type, transfer_date, move_in_date, lease_start_date, owner_name, projects(project_code, name_th, property_types(name_th))')
      .eq('is_active', true)
      .order('unit_number')

    if (filterProject) query = query.eq('project_id', filterProject)

    const { data } = await query
    setUnits((data ?? []) as unknown as UnitRow[])
    setLoading(false)
  }, [filterProject])

  useEffect(() => { load() }, [load])

  // ── Client-side filter ───────────────────────────────────────────────────
  const filtered = useMemo(() => {
    setPage(1)
    return units.filter(u => {
      if (filterProduct && u.sale_type !== filterProduct) return false
      if (search) {
        const s = search.toLowerCase()
        return (
          u.unit_number.toLowerCase().includes(s) ||
          (u.house_number ?? '').toLowerCase().includes(s) ||
          (u.owner_name ?? '').toLowerCase().includes(s) ||
          (u.projects?.project_code ?? '').toLowerCase().includes(s) ||
          (u.projects?.name_th ?? '').toLowerCase().includes(s) ||
          (PRODUCT_LABELS[u.sale_type] ?? '').toLowerCase().includes(s)
        )
      }
      return true
    })
  }, [units, filterProduct, search])

  const PAGE_SIZE = 10
  const paged = filtered.slice((page - 1) * PAGE_SIZE, page * PAGE_SIZE)

  // ── Export filtered units to CSV ──────────────────────────────
  async function handleExport() {
    if (exporting) return
    setExporting(true)
    try {
      const unitIds = filtered.map(u => u.id)
      if (unitIds.length === 0) { alert('ไม่มีข้อมูลให้ Export'); return }

      // Fetch full unit details + coverages in parallel
      const [{ data: unitFull }, { data: covRows }] = await Promise.all([
        supabase.from('units')
          .select('id, unit_number, house_number, sale_type, owner_name, owner_contact, transfer_date, move_in_date, lease_start_date, notes, projects(project_code, name_th, name_en, address, building_registration_date, property_types(name_th)), warranty_versions(version_code, name)')
          .in('id', unitIds),
        supabase.from('v_unit_warranty_coverages')
          .select('unit_id, base_date, expiry_date, extended_expiry_date, effective_expiry, warranty_status, days_remaining, warranty_types(code, name_th)')
          .in('unit_id', unitIds),
      ])

      type FullUnit = {
        id: string; unit_number: string; house_number: string | null; sale_type: string;
        owner_name: string | null; owner_contact: string | null;
        transfer_date: string | null; move_in_date: string | null; lease_start_date: string | null;
        notes: string | null;
        projects: { project_code: string; name_th: string; name_en: string | null; address: string | null;
          building_registration_date: string | null; property_types: { name_th: string } | null } | null;
        warranty_versions: { version_code: string; name: string | null } | null;
      }
      type CovRow = {
        unit_id: string; base_date: string | null; expiry_date: string | null;
        extended_expiry_date: string | null; effective_expiry: string | null;
        warranty_status: string; days_remaining: number;
        warranty_types: { code: string; name_th: string } | null;
      }

      const units = (unitFull ?? []) as unknown as FullUnit[]
      const covs = (covRows ?? []) as unknown as CovRow[]

      // Collect all warranty type codes (sorted)
      const wtCodeMap = new Map<string, string>()
      covs.forEach(c => { if (c.warranty_types) wtCodeMap.set(c.warranty_types.code, c.warranty_types.name_th) })
      const wtCodes = Array.from(wtCodeMap.keys()).sort()

      // Group coverages by unit_id
      const covByUnit = new Map<string, CovRow[]>()
      covs.forEach(c => {
        const list = covByUnit.get(c.unit_id) ?? []
        list.push(c); covByUnit.set(c.unit_id, list)
      })

      const STATUS_TH: Record<string, string> = {
        active: 'ใช้งานได้', expiring_soon: 'ใกล้หมด', critical: 'วิกฤต', expired: 'หมดอายุ',
      }

      const baseHeaders = [
        'Project Code', 'ชื่อโครงการ (TH)', 'ชื่อโครงการ (EN)', 'ประเภทอสังหา',
        'ที่อยู่โครงการ', 'วันจดทะเบียนอาคารชุด',
        'บ้านเลขที่', 'เลขที่ Unit', 'Product',
        'ชื่อเจ้าของ', 'เบอร์ติดต่อ',
        'วันโอนกรรมสิทธิ์', 'วันเข้าอยู่', 'วันเริ่มสัญญาเช่า',
        'Warranty Version', 'Warranty Version Name', 'หมายเหตุยูนิต',
      ]
      const wtHeaders: string[] = []
      wtCodes.forEach(code => {
        const name = wtCodeMap.get(code) ?? code
        wtHeaders.push(
          `[${code}] ${name} - วันเริ่มนับ`,
          `[${code}] ${name} - วันหมด (สัญญา)`,
          `[${code}] ${name} - วันหมด (ขยาย)`,
          `[${code}] ${name} - วันหมดจริง`,
          `[${code}] ${name} - สถานะ`,
          `[${code}] ${name} - วันคงเหลือ`,
        )
      })
      const headers = [...baseHeaders, ...wtHeaders]

      const fmt = (d: string | null | undefined) => d ?? ''
      const productLabel = (s: string) => PRODUCT_LABELS[s] ?? s

      const rows = filtered.map(u => {
        const full = units.find(x => x.id === u.id)
        const p = full?.projects
        const pv = full?.warranty_versions
        const baseRow: (string | number)[] = [
          p?.project_code ?? '',
          p?.name_th ?? '',
          p?.name_en ?? '',
          p?.property_types?.name_th ?? '',
          p?.address ?? '',
          fmt(p?.building_registration_date),
          full?.house_number ?? '',
          full?.unit_number ?? '',
          productLabel(full?.sale_type ?? ''),
          full?.owner_name ?? '',
          full?.owner_contact ?? '',
          fmt(full?.transfer_date),
          fmt(full?.move_in_date),
          fmt(full?.lease_start_date),
          pv?.version_code ?? '',
          pv?.name ?? '',
          full?.notes ?? '',
        ]
        const unitCovs = covByUnit.get(u.id) ?? []
        wtCodes.forEach(code => {
          const c = unitCovs.find(x => x.warranty_types?.code === code)
          baseRow.push(
            fmt(c?.base_date),
            fmt(c?.expiry_date),
            fmt(c?.extended_expiry_date),
            fmt(c?.effective_expiry),
            c ? (STATUS_TH[c.warranty_status] ?? c.warranty_status) : '',
            c ? c.days_remaining : '',
          )
        })
        return baseRow
      })

      const escapeCell = (v: string | number) => {
        const s = String(v ?? '')
        if (s.includes(',') || s.includes('"') || s.includes('\n')) {
          return '"' + s.replace(/"/g, '""') + '"'
        }
        return s
      }
      const csv = [headers, ...rows].map(r => r.map(escapeCell).join(',')).join('\r\n')
      const BOM = '\uFEFF'
      const blob = new Blob([BOM + csv], { type: 'text/csv;charset=utf-8;' })
      const url = URL.createObjectURL(blob)
      const today = new Date().toISOString().slice(0, 10)
      const projTag = selectedProject ? `_${selectedProject.project_code}` : ''
      const prodTag = filterProduct ? `_${filterProduct}` : ''
      const a = document.createElement('a')
      a.href = url
      a.download = `warranty_export${projTag}${prodTag}_${today}.csv`
      document.body.appendChild(a); a.click(); document.body.removeChild(a)
      URL.revokeObjectURL(url)
    } catch (e) {
      alert('Export ล้มเหลว: ' + (e instanceof Error ? e.message : String(e)))
    } finally {
      setExporting(false)
    }
  }

  const selectedProject = projects.find(p => p.id === filterProject)
  const projectOptions = useMemo(() => projects.map(p => ({ value: p.id, label: `${p.project_code} – ${p.name_th}` })), [projects])

  // ── Render ───────────────────────────────────────────────────────────────
  return (
    <div className="space-y-5">

      {/* ── Header ── */}
      <div>
        <h1 className="text-2xl font-bold text-slate-800">ประกันของแต่ละห้อง</h1>
        <p className="text-slate-500 text-sm mt-1">
          {selectedProject
            ? <>
                <span className="font-mono font-semibold text-blue-700">{selectedProject.project_code}</span>
                {' · '}{selectedProject.name_th}{' · '}
                <span className="font-semibold text-slate-700">{filtered.length}</span> ยูนิต
              </>
            : <><span className="font-semibold text-slate-700">{filtered.length}</span> ยูนิต</>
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
          allLabel="ทุกโครงการ"
          allowAll
          className="min-w-[260px] max-w-sm"
        />

        {/* Filter: Product */}
        <select
          className="border border-slate-200 rounded-xl px-4 py-2.5 text-sm bg-white focus:outline-none focus:ring-2 focus:ring-blue-500"
          value={filterProduct}
          onChange={e => setFilterProduct(e.target.value)}
        >
          <option value="">ทุก Product</option>
          <option value="sena">SENA (เสนา)</option>
          <option value="livnex">LivNex (ลิฟเน็กซ์)</option>
          <option value="rentnex">RentNex (เรนท์เน็กซ์)</option>
        </select>

        {/* Search */}
        <div className="relative w-full sm:w-72">
          <span className="absolute left-3.5 top-1/2 -translate-y-1/2 text-slate-300 text-xs pointer-events-none">🔍</span>
          <input
            type="text"
            placeholder="ค้นหา ยูนิต / บ้านเลขที่ / เจ้าของ / โครงการ..."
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

      {/* ── Table ── */}
      <div className="bg-white rounded-2xl border border-slate-200 overflow-hidden shadow-sm">
        {loading ? (
          <div className="flex flex-col items-center justify-center h-48 gap-2">
            <div className="w-6 h-6 border-2 border-blue-500 border-t-transparent rounded-full animate-spin" />
            <span className="text-slate-400 text-sm">กำลังโหลด...</span>
          </div>
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full text-sm">
              <thead className="bg-slate-50 border-b border-slate-100">
                <tr className="text-slate-500 text-xs font-semibold uppercase tracking-wider">
                  <th className="text-left px-5 py-4">Project ID</th>
                  <th className="text-left px-5 py-4">บ้านเลขที่</th>
                  <th className="text-left px-5 py-4">เลขที่ Unit</th>
                  <th className="text-left px-5 py-4">Product</th>
                  <th className="text-left px-5 py-4">ประเภทอสังหา</th>
                  <th className="text-left px-5 py-4">วันโอนกรรมสิทธิ์</th>
                  <th className="px-5 py-4 w-36"></th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-50">
                {paged.length === 0 && <EmptyState colSpan={7} />}
                {paged.map(u => {
                  const propertyTypeName = (u.projects as unknown as { property_types?: { name_th: string } | null })?.property_types?.name_th
                  const baseDate = u.transfer_date ?? u.move_in_date ?? u.lease_start_date ?? null

                  return (
                    <tr key={u.id} className="hover:bg-slate-50/80 transition-colors">
                      <td className="px-5 py-4">
                        <span className="font-mono text-xs font-bold text-blue-700 bg-blue-50 px-2.5 py-1 rounded-md whitespace-nowrap">
                          {u.projects?.project_code ?? '—'}
                        </span>
                      </td>
                      <td className="px-5 py-4 text-slate-600 text-sm">
                        {u.house_number ?? <span className="text-slate-300">—</span>}
                      </td>
                      <td className="px-5 py-4">
                        <span className="font-bold text-slate-900 font-mono">{u.unit_number}</span>
                      </td>
                      <td className="px-5 py-4">
                        <span className={`inline-flex px-2.5 py-1 rounded-full text-xs font-bold ${PRODUCT_CLS[u.sale_type] ?? 'bg-slate-100 text-slate-500'}`}>
                          {PRODUCT_LABELS[u.sale_type] ?? u.sale_type}
                        </span>
                      </td>
                      <td className="px-5 py-4 text-slate-600 text-sm">
                        {propertyTypeName ?? <span className="text-slate-300">—</span>}
                      </td>
                      <td className="px-5 py-4 text-slate-600 text-sm font-mono">
                        {formatDate(baseDate)}
                      </td>
                      <td className="px-5 py-4 text-right">
                        <button
                          onClick={() => navigate('/warranty/unit/' + u.id)}
                          title="ดูรายละเอียดประกัน"
                          className="inline-flex items-center gap-1.5 px-3 py-1.5 text-xs font-semibold text-blue-700 bg-blue-50 hover:bg-blue-100 border border-blue-100 rounded-lg transition-colors whitespace-nowrap"
                        >
                          <svg className="w-3.5 h-3.5" fill="none" stroke="currentColor" strokeWidth={2} viewBox="0 0 24 24">
                            <path strokeLinecap="round" strokeLinejoin="round" d="M15 12a3 3 0 11-6 0 3 3 0 016 0z" />
                            <path strokeLinecap="round" strokeLinejoin="round" d="M2.458 12C3.732 7.943 7.523 5 12 5c4.478 0 8.268 2.943 9.542 7-1.274 4.057-5.064 7-9.542 7-4.477 0-8.268-2.943-9.542-7z" />
                          </svg>
                          รายละเอียด
                        </button>
                      </td>
                    </tr>
                  )
                })}
              </tbody>
            </table>
          </div>
        )}
        <div className="px-5 py-3 border-t border-slate-100">
          <Pagination total={filtered.length} page={page} pageSize={PAGE_SIZE} onChange={setPage} />
        </div>
      </div>
    </div>
  )
}
