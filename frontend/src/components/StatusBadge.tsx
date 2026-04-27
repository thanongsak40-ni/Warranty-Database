interface Props {
  status: string
  daysRemaining?: number
}

function Dot({ color }: { color: string }) {
  return <span aria-hidden className={`w-1.5 h-1.5 rounded-full shrink-0 ${color}`} />
}

export default function StatusBadge({ status, daysRemaining }: Props) {
  if (status === 'active') {
    if (daysRemaining !== undefined && daysRemaining <= 30) {
      return (
        <span role="status" className="inline-flex items-center gap-1.5 px-2.5 py-0.5 rounded-full text-xs font-semibold whitespace-nowrap bg-red-50 text-red-700 border border-red-200">
          <Dot color="bg-red-500" />
          ใกล้หมด ({daysRemaining} วัน)
        </span>
      )
    }
    if (daysRemaining !== undefined && daysRemaining <= 90) {
      return (
        <span role="status" className="inline-flex items-center gap-1.5 px-2.5 py-0.5 rounded-full text-xs font-semibold whitespace-nowrap bg-amber-50 text-amber-700 border border-amber-200">
          <Dot color="bg-amber-400" />
          ใกล้หมด ({daysRemaining} วัน)
        </span>
      )
    }
    return (
      <span role="status" className="inline-flex items-center gap-1.5 px-2.5 py-0.5 rounded-full text-xs font-semibold whitespace-nowrap bg-emerald-50 text-emerald-700 border border-emerald-200">
        <Dot color="bg-emerald-500" />
        ยังอยู่ในประกัน
      </span>
    )
  }
  return (
    <span className="inline-flex items-center gap-1.5 px-2.5 py-0.5 rounded-full text-xs font-semibold whitespace-nowrap bg-slate-100 text-slate-500 border border-slate-200">
      <Dot color="bg-slate-400" />
      หมดประกันแล้ว
    </span>
  )
}
