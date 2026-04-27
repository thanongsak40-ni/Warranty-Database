import { useState, useRef, useEffect } from 'react'

export interface SelectOption {
  value: string
  label: string
}

interface Props {
  options: SelectOption[]
  value: string
  onChange: (v: string) => void
  placeholder?: string
  allLabel?: string
  allowAll?: boolean
  className?: string
  disabled?: boolean
}

export default function SearchableSelect({
  options,
  value,
  onChange,
  placeholder = '— เลือก —',
  allLabel = 'ทั้งหมด',
  allowAll = false,
  className = '',
  disabled = false,
}: Props) {
  const [open, setOpen]     = useState(false)
  const [search, setSearch] = useState('')
  const ref = useRef<HTMLDivElement>(null)

  const selected = options.find(o => o.value === value)
  const filtered = options.filter(o =>
    o.label.toLowerCase().includes(search.toLowerCase())
  )

  useEffect(() => {
    function handler(e: MouseEvent) {
      if (ref.current && !ref.current.contains(e.target as Node)) {
        setOpen(false)
        setSearch('')
      }
    }
    document.addEventListener('mousedown', handler)
    return () => document.removeEventListener('mousedown', handler)
  }, [])

  function pick(v: string) {
    onChange(v)
    setOpen(false)
    setSearch('')
  }

  return (
    <div ref={ref} className={`relative ${className}`}>
      {/* Trigger */}
      <button
        type="button"
        disabled={disabled}
        onClick={() => { if (!disabled) setOpen(o => !o) }}
        className={`
          w-full border border-slate-200 rounded-xl px-3.5 py-2 text-sm bg-white
          text-left flex items-center justify-between gap-2
          focus:outline-none focus:ring-2 focus:ring-blue-500 transition-shadow
          ${disabled ? 'opacity-60 cursor-not-allowed' : 'hover:border-slate-300 cursor-pointer'}
        `}
      >
        <span className={`flex-1 truncate ${selected ? 'text-slate-800' : 'text-slate-400'}`}>
          {selected ? selected.label : (allowAll ? allLabel : placeholder)}
        </span>
        <svg
          className={`w-4 h-4 text-slate-400 shrink-0 transition-transform ${open ? 'rotate-180' : ''}`}
          fill="none" viewBox="0 0 24 24" stroke="currentColor" strokeWidth={2}
        >
          <path strokeLinecap="round" strokeLinejoin="round" d="M19 9l-7 7-7-7" />
        </svg>
      </button>

      {/* Dropdown */}
      {open && (
        <div className="absolute z-[100] top-full mt-1 left-0 right-0 bg-white border border-slate-200 rounded-xl shadow-xl overflow-hidden">
          {/* Search box */}
          <div className="p-2 border-b border-slate-100 bg-slate-50">
            <input
              autoFocus
              type="text"
              placeholder="ค้นหา..."
              value={search}
              onChange={e => setSearch(e.target.value)}
              className="w-full border border-slate-200 rounded-lg px-3 py-1.5 text-sm focus:outline-none focus:ring-1 focus:ring-blue-400 bg-white"
              onClick={e => e.stopPropagation()}
            />
          </div>

          {/* Options list */}
          <div className="max-h-56 overflow-y-auto">
            {allowAll && (
              <button
                type="button"
                onClick={() => pick('')}
                className={`w-full text-left px-4 py-2.5 text-sm transition-colors ${
                  !value
                    ? 'text-blue-600 font-semibold bg-blue-50/60'
                    : 'text-slate-500 hover:bg-slate-50'
                }`}
              >
                {allLabel}
              </button>
            )}

            {filtered.length === 0 && (
              <p className="px-4 py-4 text-xs text-slate-400 text-center">ไม่พบข้อมูล</p>
            )}

            {filtered.map(o => (
              <button
                key={o.value}
                type="button"
                onClick={() => pick(o.value)}
                className={`w-full text-left px-4 py-2.5 text-sm transition-colors ${
                  o.value === value
                    ? 'text-blue-600 font-semibold bg-blue-50/60'
                    : 'text-slate-700 hover:bg-slate-50'
                }`}
              >
                {o.label}
              </button>
            ))}
          </div>
        </div>
      )}
    </div>
  )
}
