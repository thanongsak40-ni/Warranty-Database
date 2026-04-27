# Warranty Database (SENA / LivNex / RentNex)

ระบบจัดการประกันยูนิตและพื้นที่ส่วนกลาง สำหรับโครงการอสังหาฯ ของ SENA

## Stack

- **Backend:** FastAPI + Supabase (Python 3.11+)
- **Frontend:** React 18 + TypeScript + Vite + Tailwind CSS
- **Database:** PostgreSQL (Supabase managed)

## Local development

### 1. Clone

```bash
git clone https://github.com/thanongsak40-ni/Warranty-Database.git
cd Warranty-Database
```

### 2. Backend

```bash
cd api
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
cp .env.example .env
# แก้ .env ใส่ Supabase credentials
uvicorn main:app --reload --port 8001
```

API docs: http://localhost:8001/docs

### 3. Frontend

```bash
cd frontend
npm install
cp .env.example .env.local
# แก้ .env.local ใส่ Supabase URL + ANON key
npm run dev
```

UI: http://localhost:5173

## Database

Migration SQL files อยู่ใน [database/](database/) เรียงตามลำดับเลข (001 → 051)

รันผ่าน Supabase SQL Editor หรือ psql ตามลำดับ

## Deploy

- **Frontend:** Vercel / Netlify (build command: `npm run build`, output: `dist/`)
- **Backend:** Railway / Render / Fly.io (start: `uvicorn main:app --host 0.0.0.0 --port $PORT`)
- **Database:** Supabase hosted PostgreSQL

อย่าลืม set environment variables ทั้ง 2 ฝั่งตามไฟล์ `.env.example`

## โครงสร้าง

```
api/         FastAPI backend
frontend/    React + Vite app
database/    SQL migrations
docs/        สถาปัตยกรรม + ER diagram
```
