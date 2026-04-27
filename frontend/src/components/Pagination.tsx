interface Props {
  total: number
  page: number        // 1-based
  pageSize?: number
  onChange: (page: number) => void
}

export default function Pagination({ total, page, pageSize = 10, onChange }: Props) {
  const totalPages = Math.max(1, Math.ceil(total / pageSize))
  if (totalPages <= 1 && total <= pageSize) return null

  const start = (page - 1) * pageSize + 1
  const end   = Math.min(page * pageSize, total)

  // Build visible page numbers (max 7 slots)
  function getPages(): (number | '...')[] {
    if (totalPages <= 7) return Array.from({ length: totalPages }, (_, i) => i + 1)
    const pages: (number | '...')[] = [1]
    if (page > 3) pages.push('...')
    for (let i = Math.max(2, page - 1); i <= Math.min(totalPages - 1, page + 1); i++) pages.push(i)
    if (page < totalPages - 2) pages.push('...')
    pages.push(totalPages)
    return pages
  }

  const btnBase = 'w-8 h-8 rounded-lg text-sm font-medium flex items-center justify-center transition-colors'

  return (
    <div className="flex items-center justify-between px-1 pt-3">
      <p className="text-xs text-slate-400">
        แสดง <span className="font-semibold text-slate-600">{start}–{end}</span> จาก <span className="font-semibold text-slate-600">{total}</span> รายการ
      </p>
      <div className="flex items-center gap-1">
        <button
          disabled={page === 1}
          onClick={() => onChange(page - 1)}
          className={`${btnBase} ${page === 1 ? 'text-slate-300 bg-slate-50/60 cursor-not-allowed' : 'text-slate-500 hover:bg-slate-100'}`}
          aria-label="หน้าก่อน"
        >
          <svg className="w-4 h-4" fill="none" stroke="currentColor" strokeWidth={2} viewBox="0 0 24 24">
            <path strokeLinecap="round" strokeLinejoin="round" d="M15 19l-7-7 7-7" />
          </svg>
        </button>

        {getPages().map((p, i) =>
          p === '...'
            ? <span key={`e${i}`} className="w-8 text-center text-slate-400 text-sm">…</span>
            : <button
                key={p}
                onClick={() => onChange(p as number)}
                className={`${btnBase} ${p === page ? 'bg-blue-600 text-white shadow-sm' : 'text-slate-600 hover:bg-slate-100'}`}
              >{p}</button>
        )}

        <button
          disabled={page === totalPages}
          onClick={() => onChange(page + 1)}
          className={`${btnBase} ${page === totalPages ? 'text-slate-300 bg-slate-50/60 cursor-not-allowed' : 'text-slate-500 hover:bg-slate-100'}`}
          aria-label="หน้าถัดไป"
        >
          <svg className="w-4 h-4" fill="none" stroke="currentColor" strokeWidth={2} viewBox="0 0 24 24">
            <path strokeLinecap="round" strokeLinejoin="round" d="M9 5l7 7-7 7" />
          </svg>
        </button>
      </div>
    </div>
  )
}
