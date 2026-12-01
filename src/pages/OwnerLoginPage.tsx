import { useState, type FormEvent } from 'react';
import { LockKeyhole } from 'lucide-react';
import { supabase } from '../lib/supabase';

export default function OwnerLoginPage() {
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState('');
  const submit = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    if (!supabase) { setMessage('إعدادات Supabase غير مكتملة.'); return; }
    setBusy(true); setMessage('');
    const { error } = await supabase.auth.signInWithPassword({ email: email.trim(), password });
    if (error) setMessage('بيانات الدخول غير صحيحة أو الحساب غير مفعل.');
    setBusy(false);
  };
  return <main dir="rtl" className="grid min-h-screen place-items-center bg-slate-50 p-5"><form onSubmit={submit} className="panel w-full max-w-md space-y-5 p-7"><div className="text-center"><div className="mx-auto grid h-14 w-14 place-items-center rounded-2xl bg-orange-500 text-white"><LockKeyhole /></div><h1 className="mt-4 text-2xl font-bold">دخول الإدارة</h1><p className="mt-2 text-sm text-slate-500">استخدم البريد وكلمة المرور الخاصة بالحساب.</p></div><label className="block text-sm font-semibold">البريد الإلكتروني<input required type="email" value={email} onChange={(event) => setEmail(event.target.value)} className="mt-2 h-12 w-full rounded-lg border px-3 font-normal" autoComplete="username" /></label><label className="block text-sm font-semibold">كلمة المرور<input required type="password" value={password} onChange={(event) => setPassword(event.target.value)} className="mt-2 h-12 w-full rounded-lg border px-3 font-normal" autoComplete="current-password" /></label>{message && <p className="rounded-lg bg-rose-50 p-3 text-sm text-rose-700">{message}</p>}<button disabled={busy} className="w-full rounded-xl bg-orange-500 px-5 py-3 font-bold text-white disabled:opacity-50">{busy ? 'جارٍ التحقق...' : 'دخول آمن'}</button><a href="/" className="block text-center text-sm text-orange-600">العودة إلى المتجر</a></form></main>;
}
