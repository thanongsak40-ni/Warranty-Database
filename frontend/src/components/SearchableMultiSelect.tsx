import { useState, useRef, useEffect } from 'react'
import type { SelectOption } from './SearchableSelect'

interface Props {
  options: SelectOption[]
  value: string[]
  onChange: (v: string[]) => void
  placeholder?: string
  className?: string
  disabled?: boolean
  /** ข้อความย่อเมื่อเลือกหลายตัว เช่น 'โครงการ' → "3 โครงการ" */
  itemLabel?: string
}

export default function SearchableMultiSelect({
  options,
  value,
  onChange,
  placeholder = '— เลือก —',
  className = '',
  disabled = false,
  itemLabel = 'รายการ',
}: Props) {
  const [open, setOpen]     = useState(false)
  const [search, setSearch] = useState('')
  const ref = useRef<HTMLDivElement>(null)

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

  function toggle(v: string) {
    if (value.includes(v)) onChange(value.filter(x => x !== v))
    else onChange([...value, v])
  }

  function clear(e: React.MouseEvent) {
    e.stopPropagation()
    onChange([])
  }

  const label =
    value.length === 0
      ? placeholder
      : value.length === 1
        ? (options.find(o => o.value === value[0])?.label ?? '1 ' + itemLabel)
        : `${value.length} ${itemLabel}`

  return (
    <div ref={ref} className={`relative ${className}`}>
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
        <span className={`flex-1 truncate ${value.length ? 'text-slate-800 font-medium' : 'text-slate-400'}`}>
          {label}
        </span>
        <span className="flex items-center gap-1.5 shrink-0">
          {value.length > 0 && (
            <span
              onClick={clear}
              className="w-5 h-5 rounded-full flex items-center justify-center text-slate-400 hover:bg-slate-100 hover:text-slate-600"
              aria-label="ล้าง"
            >
              <svg className="w-3 h-3" fill="none" viewBox="0 0 24 24" stroke="currentColor" strokeWidth={2.5}>
                <path strokeLinecap="round" strokeLinejoin="round" d="M6 6l12 12M6 18L18 6" />
              </svg>
            </span>
          )}
          <svg
            className={`w-4 h-4 text-slate-400 transition-transform ${open ? 'rotate-180' : ''}`}
            fill="none" viewBox="0 0 24 24" stroke="currentColor" strokeWidth={2}
          >
            <path strokeLinecap="round" strokeLinejoin="round" d="M19 9l-7 7-7-7" />
          </svg>
        </span>
      </button>

      {open && (
        <div className="absolute z-[100] top-full mt-1 left-0 right-0 bg-white border border-slate-200 rounded-xl shadow-xl overflow-hidden">
          <div className="p-2 border-b border-slate-100 bg-slate-50">
            <input
              autoFocus
              type="text"
              placeholder="ค้นหา..."
              value={search}
              onChange={e => setSearch(e.target.value)}
              className="w-full border border-slate-200 rounded-lg px-3 py-1.5 text-sm focus:outline-none focus:ring-1 focus:ring-blue-400 bg-white"
            />
          </div>

          <div className="max-h-56 overflow-y-auto">
            {filtered.length === 0 && (
              <p className="px-4 py-4 text-xs text-slate-400 text-center">ไม่พบข้อมูล</p>
            )}

            {filtered.map(o => {
              const checked = value.includes(o.value)
              return (
                <button
                  key={o.value}
                  type="button"
                  onClick={() => toggle(o.value)}
                  className={`w-full text-left px-3 py-2 text-sm flex items-center gap-2.5 transition-colors ${
                    checked ? 'bg-blue-50/60' : 'hover:bg-slate-50'
                  }`}
                >
                  <span className={`w-4 h-4 rounded border flex items-center justify-center shrink-0 ${
                    checked ? 'bg-blue-600 border-blue-600 text-white' : 'border-slate-300 bg-white'
                  }`}>
                    {checked && (
                      <svg className="w-3 h-3" fill="none" viewBox="0 0 24 24" stroke="currentColor" strokeWidth={3}>
                        <path strokeLinecap="round" strokeLinejoin="round" d="M5 13l4 4L19 7" />
                      </svg>
                    )}
                  </span>
                  <span className={checked ? 'text-blue-700 font-medium' : 'text-slate-700'}>{o.label}</span>
                </button>
              )
            })}
          </div>

          {value.length > 0 && (
            <div className="border-t border-slate-100 p-2 bg-slate-50 flex items-center justify-between">
              <span className="text-xs text-slate-500">เลือกแล้ว {value.length}</span>
              <button
                type="button"
                onClick={() => onChange([])}
                className="text-xs text-blue-600 hover:text-blue-700 font-medium"
              >
                ล้างการเลือก
              </button>
            </div>
          )}
        </div>
      )}
    </div>
  )
}
