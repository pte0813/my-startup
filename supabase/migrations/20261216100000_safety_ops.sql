-- 안전·운영 보강: ① 비상 연락처 ② 나이대·성별(선택, 동의) ③ 긴급 도움 요청 ④ 취소·환불 기록
-- 모두 추가형 변경이라 되돌리기 쉽다. 새 표는 RLS를 켜고, 쓰기는 서버(service_role)만 한다.

-- ① ② 프로필 확장: 회원이 자기 행에서만 바꿀 수 있다(기존 "본인 행" 정책 + 컬럼 권한)
alter table public.profiles
  add column if not exists emergency_name  text check (emergency_name is null or char_length(emergency_name) between 1 and 50),
  add column if not exists emergency_phone text check (emergency_phone is null or emergency_phone ~ '^[0-9+() -]{7,20}$'),
  add column if not exists age_band        text check (age_band is null or age_band in ('20-24', '25-29', '30-34', '35-39', '40+')),
  add column if not exists gender          text check (gender is null or gender in ('female', 'male', 'other')),
  add column if not exists demographic_consent boolean not null default false,
  add column if not exists demographic_consent_at timestamptz;
grant insert (emergency_name, emergency_phone, age_band, gender, demographic_consent, demographic_consent_at) on public.profiles to authenticated;
grant update (emergency_name, emergency_phone, age_band, gender, demographic_consent, demographic_consent_at) on public.profiles to authenticated;

-- ③ 긴급 도움 요청: 회원은 자기 요청만 조회, 등록·처리는 서버만
create table if not exists public.emergency_alerts (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references auth.users (id) on delete cascade,
  trip_id    uuid references public.trips (id) on delete set null,
  message    text not null default '' check (char_length(message) <= 500),
  status     text not null default 'open' check (status in ('open', 'handling', 'resolved')),
  note       text not null default '' check (char_length(note) <= 500),
  handled_by uuid references auth.users (id) on delete set null,
  handled_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists emergency_alerts_status on public.emergency_alerts (status, created_at desc);
create index if not exists emergency_alerts_user on public.emergency_alerts (user_id, created_at desc);
alter table public.emergency_alerts enable row level security;
revoke all on public.emergency_alerts from anon, authenticated;
grant select on public.emergency_alerts to authenticated;
create policy "내 긴급 요청만 조회" on public.emergency_alerts for select to authenticated using (user_id = auth.uid());

-- ④ 취소·환불 기록(실제 환불은 결제사 연동 전이라 운영이 처리 상태를 표시한다)
alter table public.trip_applications
  add column if not exists cancelled_at  timestamptz,
  add column if not exists cancel_reason text check (cancel_reason is null or char_length(cancel_reason) <= 300),
  add column if not exists cancelled_by  text check (cancelled_by is null or cancelled_by in ('member', 'operator')),
  add column if not exists refund_amount integer not null default 0 check (refund_amount >= 0),
  add column if not exists refund_status text not null default 'none' check (refund_status in ('none', 'pending', 'done'));

-- 취소 알림 종류 추가(기존 제약을 지우고 다시 만든다)
alter table public.notifications drop constraint if exists notifications_kind_check;
alter table public.notifications add constraint notifications_kind_check
  check (kind in ('reunion_match', 'manner_badge', 'trust_down', 'level_up', 'coupon', 'title', 'crew', 'seats_low', 'trip_cancelled'));
