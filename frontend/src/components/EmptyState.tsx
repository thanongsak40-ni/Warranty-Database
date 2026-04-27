interface Props {
  message?: string
  /** สำหรับใช้ใน <td colSpan=...> ให้ส่ง colSpan; ถ้าไม่ส่งจะ render เป็น div */
  colSpan?: number
  className?: string
}

function Inner({ message = 'ไม่พบข้อมูล' }: { message?: string }) {
  return (
    <div className="flex flex-col items-center justify-center gap-3 py-12 text-slate-400">
      <div className="w-14 h-14 rounded-2xl bg-slate-50 flex items-center justify-center">
        <svg className="w-7 h-7 text-slate-300" fill="none" viewBox="0 0 24 24" stroke="currentColor" strokeWidth={1.5}>
          <path strokeLinecap="round" strokeLinejoin="round" d="M20 13V6a2 2 0 00-2-2H6a2 2 0 00-2 2v7m16 0l-2 6a2 2 0 01-2 2H8a2 2 0 01-2-2l-2-6m16 0H4m5 0v2a1 1 0 001 1h4a1 1 0 001-1v-2" />
        </svg>
      </div>
      <p className="text-sm">{message}</p>
    </div>
  )
}

export default function EmptyState({ message, colSpan, className = '' }: Props) {
  if (colSpan) {
    return (
      <tr>
        <td colSpan={colSpan} className={`text-center ${className}`}>
          <Inner message={message} />
        </td>
      </tr>
    )
  }
  return (
    <div className={className}>
      <Inner message={message} />
    </div>
  )
}
