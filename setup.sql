CREATE TABLE transactions (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id UUID NOT NULL,
  email TEXT NOT NULL DEFAULT '',
  amount DECIMAL(12,2) NOT NULL,
  description TEXT NOT NULL DEFAULT 'Wallet Funding',
  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'approved', 'rejected')),
  approved_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

ALTER TABLE transactions ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Admin ALL transactions" ON transactions FOR ALL USING (auth.role() = 'authenticated');

CREATE POLICY "User INSERT transactions" ON transactions FOR INSERT WITH CHECK (auth.uid() = user_id);

CREATE POLICY "User SELECT own transactions" ON transactions FOR SELECT USING (auth.uid() = user_id);

CREATE TABLE IF NOT EXISTS profiles (
  id UUID PRIMARY KEY REFERENCES auth.users(id),
  email TEXT,
  full_name TEXT DEFAULT '',
  wallet_balance DECIMAL(12,2) DEFAULT 0,
  is_banned BOOLEAN DEFAULT false,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

ALTER TABLE profiles ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Public SELECT profiles" ON profiles FOR SELECT USING (true);

CREATE POLICY "User UPDATE own profile" ON profiles FOR UPDATE USING (auth.uid() = id);

CREATE TABLE IF NOT EXISTS inventory (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  category TEXT NOT NULL,
  title TEXT NOT NULL,
  base_price DECIMAL(12,2) NOT NULL,
  image_url TEXT,
  description TEXT,
  custom_attributes JSONB,
  fulfillment_notes TEXT,
  status TEXT DEFAULT 'available',
  created_at TIMESTAMPTZ DEFAULT NOW()
);

ALTER TABLE inventory ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Public SELECT inventory" ON inventory FOR SELECT USING (true);

CREATE POLICY "Admin ALL inventory" ON inventory FOR ALL USING (auth.role() = 'authenticated');

CREATE TABLE IF NOT EXISTS support_tickets (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id UUID,
  email TEXT,
  query TEXT,
  message TEXT,
  status TEXT DEFAULT 'open',
  admin_response TEXT,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

ALTER TABLE support_tickets ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Admin ALL support_tickets" ON support_tickets FOR ALL USING (auth.role() = 'authenticated');

CREATE POLICY "User INSERT support_tickets" ON support_tickets FOR INSERT WITH CHECK (auth.uid() = user_id);

CREATE POLICY "User SELECT own support_tickets" ON support_tickets FOR SELECT USING (auth.uid() = user_id);

CREATE TABLE IF NOT EXISTS system_config (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  bank_name TEXT,
  account_number TEXT,
  account_holder_name TEXT,
  crypto_wallet_address TEXT,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

ALTER TABLE system_config ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Admin ALL system_config" ON system_config FOR ALL USING (auth.role() = 'authenticated');

CREATE POLICY "Authenticated SELECT system_config" ON system_config FOR SELECT USING (auth.role() = 'authenticated');

CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER AS $$
BEGIN
  INSERT INTO public.profiles (id, email, full_name, wallet_balance)
  VALUES (NEW.id, NEW.email, '', 0);
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;

CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();