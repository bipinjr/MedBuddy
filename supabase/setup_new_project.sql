-- ============================================================
-- MedBuddy Full Database Setup
-- Run this entire script in your Supabase SQL Editor
-- Project: ccnjsyyroqkzcpphfcqg
-- ============================================================

-- ============================================================
-- MIGRATION 1: Core Tables (patients, medicines, medicine_logs)
-- ============================================================

-- Create patients table
CREATE TABLE IF NOT EXISTS public.patients (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  email TEXT NOT NULL,
  phone TEXT,
  language TEXT NOT NULL DEFAULT 'en',
  caregiver_email TEXT,
  created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
);

ALTER TABLE public.patients ENABLE ROW LEVEL SECURITY;

CREATE UNIQUE INDEX IF NOT EXISTS idx_patients_user_id ON public.patients(user_id);

DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename='patients' AND policyname='Users can view their own patient record') THEN
    CREATE POLICY "Users can view their own patient record" ON public.patients FOR SELECT USING (auth.uid() = user_id);
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename='patients' AND policyname='Users can create their own patient record') THEN
    CREATE POLICY "Users can create their own patient record" ON public.patients FOR INSERT WITH CHECK (auth.uid() = user_id);
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename='patients' AND policyname='Users can update their own patient record') THEN
    CREATE POLICY "Users can update their own patient record" ON public.patients FOR UPDATE USING (auth.uid() = user_id);
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename='patients' AND policyname='Users can delete their own patient record') THEN
    CREATE POLICY "Users can delete their own patient record" ON public.patients FOR DELETE USING (auth.uid() = user_id);
  END IF;
END $$;

-- Create medicines table
CREATE TABLE IF NOT EXISTS public.medicines (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  patient_id UUID NOT NULL REFERENCES public.patients(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  dosage TEXT NOT NULL,
  frequency TEXT NOT NULL,
  instructions TEXT,
  reminder_times TEXT[] DEFAULT '{}',
  start_date DATE,
  end_date DATE,
  is_active BOOLEAN NOT NULL DEFAULT true,
  medicine_photo_url TEXT,
  created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
);

ALTER TABLE public.medicines ENABLE ROW LEVEL SECURITY;

DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename='medicines' AND policyname='Users can view their own medicines') THEN
    CREATE POLICY "Users can view their own medicines" ON public.medicines FOR SELECT
      USING (EXISTS (SELECT 1 FROM public.patients WHERE patients.id = medicines.patient_id AND patients.user_id = auth.uid()));
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename='medicines' AND policyname='Users can create medicines for themselves') THEN
    CREATE POLICY "Users can create medicines for themselves" ON public.medicines FOR INSERT
      WITH CHECK (EXISTS (SELECT 1 FROM public.patients WHERE patients.id = medicines.patient_id AND patients.user_id = auth.uid()));
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename='medicines' AND policyname='Users can update their own medicines') THEN
    CREATE POLICY "Users can update their own medicines" ON public.medicines FOR UPDATE
      USING (EXISTS (SELECT 1 FROM public.patients WHERE patients.id = medicines.patient_id AND patients.user_id = auth.uid()));
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename='medicines' AND policyname='Users can delete their own medicines') THEN
    CREATE POLICY "Users can delete their own medicines" ON public.medicines FOR DELETE
      USING (EXISTS (SELECT 1 FROM public.patients WHERE patients.id = medicines.patient_id AND patients.user_id = auth.uid()));
  END IF;
END $$;

-- Create medicine_logs table
CREATE TABLE IF NOT EXISTS public.medicine_logs (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  medicine_id UUID NOT NULL REFERENCES public.medicines(id) ON DELETE CASCADE,
  patient_id UUID NOT NULL REFERENCES public.patients(id) ON DELETE CASCADE,
  scheduled_time TIMESTAMP WITH TIME ZONE NOT NULL,
  taken_at TIMESTAMP WITH TIME ZONE,
  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'taken', 'missed', 'snoozed')),
  created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
);

ALTER TABLE public.medicine_logs ENABLE ROW LEVEL SECURITY;

DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename='medicine_logs' AND policyname='Users can view their own medicine logs') THEN
    CREATE POLICY "Users can view their own medicine logs" ON public.medicine_logs FOR SELECT
      USING (EXISTS (SELECT 1 FROM public.patients WHERE patients.id = medicine_logs.patient_id AND patients.user_id = auth.uid()));
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename='medicine_logs' AND policyname='Users can create their own medicine logs') THEN
    CREATE POLICY "Users can create their own medicine logs" ON public.medicine_logs FOR INSERT
      WITH CHECK (EXISTS (SELECT 1 FROM public.patients WHERE patients.id = medicine_logs.patient_id AND patients.user_id = auth.uid()));
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename='medicine_logs' AND policyname='Users can update their own medicine logs') THEN
    CREATE POLICY "Users can update their own medicine logs" ON public.medicine_logs FOR UPDATE
      USING (EXISTS (SELECT 1 FROM public.patients WHERE patients.id = medicine_logs.patient_id AND patients.user_id = auth.uid()));
  END IF;
END $$;

-- Auto-create patient profile on signup
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER AS $$
BEGIN
  INSERT INTO public.patients (user_id, name, email, phone, language, caregiver_email)
  VALUES (
    NEW.id,
    COALESCE(NEW.raw_user_meta_data->>'name', ''),
    NEW.email,
    COALESCE(NEW.raw_user_meta_data->>'phone', ''),
    COALESCE(NEW.raw_user_meta_data->>'language', 'en'),
    COALESCE(NEW.raw_user_meta_data->>'caregiver_email', '')
  );
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- ============================================================
-- MIGRATION 2: Family Members
-- ============================================================

CREATE TABLE IF NOT EXISTS public.family_members (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  patient_id UUID NOT NULL,
  full_name TEXT NOT NULL,
  relationship TEXT NOT NULL,
  email TEXT NOT NULL,
  phone TEXT,
  language TEXT NOT NULL DEFAULT 'en',
  alert_on_missed BOOLEAN NOT NULL DEFAULT true,
  alert_on_weekly_report BOOLEAN NOT NULL DEFAULT true,
  alert_on_refill BOOLEAN NOT NULL DEFAULT false,
  is_active BOOLEAN NOT NULL DEFAULT true,
  joined_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now(),
  created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
);

ALTER TABLE public.family_members ENABLE ROW LEVEL SECURITY;

DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename='family_members' AND policyname='Users can view their own family members') THEN
    CREATE POLICY "Users can view their own family members" ON public.family_members FOR SELECT
      USING (EXISTS (SELECT 1 FROM patients WHERE patients.id = family_members.patient_id AND patients.user_id = auth.uid()));
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename='family_members' AND policyname='Users can create family members') THEN
    CREATE POLICY "Users can create family members" ON public.family_members FOR INSERT
      WITH CHECK (EXISTS (SELECT 1 FROM patients WHERE patients.id = family_members.patient_id AND patients.user_id = auth.uid()));
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename='family_members' AND policyname='Users can update their own family members') THEN
    CREATE POLICY "Users can update their own family members" ON public.family_members FOR UPDATE
      USING (EXISTS (SELECT 1 FROM patients WHERE patients.id = family_members.patient_id AND patients.user_id = auth.uid()));
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename='family_members' AND policyname='Users can delete their own family members') THEN
    CREATE POLICY "Users can delete their own family members" ON public.family_members FOR DELETE
      USING (EXISTS (SELECT 1 FROM patients WHERE patients.id = family_members.patient_id AND patients.user_id = auth.uid()));
  END IF;
END $$;

-- ============================================================
-- MIGRATION 3: Reminder Events
-- ============================================================

CREATE TABLE IF NOT EXISTS public.reminder_events (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  medicine_id UUID NOT NULL REFERENCES public.medicines(id) ON DELETE CASCADE,
  patient_id UUID NOT NULL REFERENCES public.patients(id) ON DELETE CASCADE,
  caretaker_email TEXT,
  scheduled_date DATE NOT NULL DEFAULT CURRENT_DATE,
  scheduled_time TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'pending',
  sent_at TIMESTAMP WITH TIME ZONE,
  taken_at TIMESTAMP WITH TIME ZONE,
  escalation_sent_at TIMESTAMP WITH TIME ZONE,
  created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now(),
  UNIQUE(medicine_id, scheduled_date, scheduled_time)
);

ALTER TABLE public.reminder_events ENABLE ROW LEVEL SECURITY;

DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename='reminder_events' AND policyname='Users can view own reminder events') THEN
    CREATE POLICY "Users can view own reminder events" ON public.reminder_events FOR SELECT
      USING (EXISTS (SELECT 1 FROM public.patients WHERE patients.id = reminder_events.patient_id AND patients.user_id = auth.uid()));
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename='reminder_events' AND policyname='Users can create own reminder events') THEN
    CREATE POLICY "Users can create own reminder events" ON public.reminder_events FOR INSERT
      WITH CHECK (EXISTS (SELECT 1 FROM public.patients WHERE patients.id = reminder_events.patient_id AND patients.user_id = auth.uid()));
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename='reminder_events' AND policyname='Users can update own reminder events') THEN
    CREATE POLICY "Users can update own reminder events" ON public.reminder_events FOR UPDATE
      USING (EXISTS (SELECT 1 FROM public.patients WHERE patients.id = reminder_events.patient_id AND patients.user_id = auth.uid()));
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename='reminder_events' AND policyname='Service role full access to reminder events') THEN
    CREATE POLICY "Service role full access to reminder events" ON public.reminder_events FOR ALL TO service_role USING (true) WITH CHECK (true);
  END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_reminder_events_schedule ON public.reminder_events(scheduled_date, scheduled_time, status);
CREATE INDEX IF NOT EXISTS idx_reminder_events_patient ON public.reminder_events(patient_id, scheduled_date);

-- ============================================================
-- MIGRATION 4: Reminder Send Logs
-- ============================================================

CREATE TABLE IF NOT EXISTS public.reminder_send_logs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  medicine_id uuid NOT NULL,
  patient_id uuid NOT NULL,
  patient_email text NOT NULL,
  scheduled_for_date date NOT NULL,
  scheduled_for_time text NOT NULL,
  status text NOT NULL DEFAULT 'pending',
  sent_at timestamptz,
  error_message text,
  language_used text DEFAULT 'en',
  delivery_channel text DEFAULT 'email',
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.reminder_send_logs ENABLE ROW LEVEL SECURITY;

DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename='reminder_send_logs' AND policyname='Service role full access to reminder_send_logs') THEN
    CREATE POLICY "Service role full access to reminder_send_logs" ON public.reminder_send_logs FOR ALL TO service_role USING (true) WITH CHECK (true);
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename='reminder_send_logs' AND policyname='Users can view their own reminder_send_logs') THEN
    CREATE POLICY "Users can view their own reminder_send_logs" ON public.reminder_send_logs FOR SELECT TO public
      USING (EXISTS (SELECT 1 FROM patients WHERE patients.id = reminder_send_logs.patient_id AND patients.user_id = auth.uid()));
  END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_reminder_send_logs_dedup
  ON public.reminder_send_logs (medicine_id, scheduled_for_date, scheduled_for_time, status);

-- ============================================================
-- MIGRATION 5: Storage Bucket for Medicine Photos
-- ============================================================

INSERT INTO storage.buckets (id, name, public)
VALUES ('medicine-photos', 'medicine-photos', true)
ON CONFLICT (id) DO NOTHING;

DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename='objects' AND policyname='Authenticated users can upload medicine photos') THEN
    CREATE POLICY "Authenticated users can upload medicine photos" ON storage.objects FOR INSERT TO authenticated WITH CHECK (bucket_id = 'medicine-photos');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename='objects' AND policyname='Anyone can view medicine photos') THEN
    CREATE POLICY "Anyone can view medicine photos" ON storage.objects FOR SELECT USING (bucket_id = 'medicine-photos');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename='objects' AND policyname='Authenticated users can update medicine photos') THEN
    CREATE POLICY "Authenticated users can update medicine photos" ON storage.objects FOR UPDATE TO authenticated USING (bucket_id = 'medicine-photos');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename='objects' AND policyname='Authenticated users can delete medicine photos') THEN
    CREATE POLICY "Authenticated users can delete medicine photos" ON storage.objects FOR DELETE TO authenticated USING (bucket_id = 'medicine-photos');
  END IF;
END $$;

-- ============================================================
-- MIGRATION 6: Alert History
-- ============================================================

CREATE TABLE IF NOT EXISTS public.alert_history (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  patient_id UUID NOT NULL,
  alert_type TEXT NOT NULL DEFAULT 'reminder',
  medicine_id UUID,
  medicine_name TEXT,
  dosage TEXT,
  recipient_email TEXT NOT NULL,
  recipient_name TEXT,
  scheduled_date DATE,
  scheduled_time TEXT,
  status TEXT NOT NULL DEFAULT 'pending',
  delivery_channel TEXT DEFAULT 'email',
  language_used TEXT DEFAULT 'en',
  message_preview TEXT,
  error_message TEXT,
  created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
);

ALTER TABLE public.alert_history ENABLE ROW LEVEL SECURITY;

DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename='alert_history' AND policyname='Users can view own alert history') THEN
    CREATE POLICY "Users can view own alert history" ON public.alert_history FOR SELECT TO authenticated
      USING (EXISTS (SELECT 1 FROM patients WHERE patients.id = alert_history.patient_id AND patients.user_id = auth.uid()));
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename='alert_history' AND policyname='Service role full access to alert_history') THEN
    CREATE POLICY "Service role full access to alert_history" ON public.alert_history FOR ALL TO service_role USING (true) WITH CHECK (true);
  END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_alert_history_patient_id ON public.alert_history(patient_id);
CREATE INDEX IF NOT EXISTS idx_alert_history_created_at ON public.alert_history(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_alert_history_alert_type ON public.alert_history(alert_type);
CREATE INDEX IF NOT EXISTS idx_alert_history_status ON public.alert_history(status);

-- ============================================================
-- MIGRATION 7: Health Data
-- ============================================================

CREATE TABLE IF NOT EXISTS public.health_data (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  patient_id UUID NOT NULL,
  date DATE NOT NULL DEFAULT CURRENT_DATE,
  steps INTEGER DEFAULT 0,
  sleep_minutes INTEGER DEFAULT 0,
  heart_rate_avg INTEGER,
  calories INTEGER DEFAULT 0,
  source TEXT DEFAULT 'manual',
  synced_at TIMESTAMP WITH TIME ZONE DEFAULT now(),
  created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now(),
  UNIQUE (patient_id, date)
);

ALTER TABLE public.health_data ENABLE ROW LEVEL SECURITY;

DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename='health_data' AND policyname='Users can view own health data') THEN
    CREATE POLICY "Users can view own health data" ON public.health_data FOR SELECT TO authenticated
      USING (EXISTS (SELECT 1 FROM patients WHERE patients.id = health_data.patient_id AND patients.user_id = auth.uid()));
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename='health_data' AND policyname='Users can insert own health data') THEN
    CREATE POLICY "Users can insert own health data" ON public.health_data FOR INSERT TO authenticated
      WITH CHECK (EXISTS (SELECT 1 FROM patients WHERE patients.id = health_data.patient_id AND patients.user_id = auth.uid()));
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename='health_data' AND policyname='Users can update own health data') THEN
    CREATE POLICY "Users can update own health data" ON public.health_data FOR UPDATE TO authenticated
      USING (EXISTS (SELECT 1 FROM patients WHERE patients.id = health_data.patient_id AND patients.user_id = auth.uid()));
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename='health_data' AND policyname='Service role full access to health_data') THEN
    CREATE POLICY "Service role full access to health_data" ON public.health_data FOR ALL TO service_role USING (true) WITH CHECK (true);
  END IF;
END $$;

-- ============================================================
-- ALL DONE! Your MedBuddy database is ready.
-- ============================================================
