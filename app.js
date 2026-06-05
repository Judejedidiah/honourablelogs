(function () {
  'use strict';

  var SUPABASE_URL = 'https://nxwkwkjykyvhnkhblshn.supabase.co';
  var SUPABASE_ANON_KEY = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Im54d2t3a2p5a3l2aG5raGJsc2huIiwicm9sZSI6ImFub24iLCJpYXQiOjE3Nzk5Njg3MTMsImV4cCI6MjA5NTU0NDcxM30.lHdb6Xp6Yy2Oh3cOVu7YTnBbtd_d0AYMyitzZHAsq0c';

  var IS_PLACEHOLDER_KEY = !SUPABASE_ANON_KEY || SUPABASE_ANON_KEY.indexOf('PASTE_YOUR') !== -1 || SUPABASE_ANON_KEY.length < 20;

  var supabase = null;

  try {
    if (typeof window.supabase !== 'undefined' && typeof window.supabase.createClient === 'function') {
      supabase = window.supabase.createClient(SUPABASE_URL, SUPABASE_ANON_KEY);
      window.__supabase = supabase;
      window.supabaseClient = supabase;
      console.log('[HLM] Supabase client created successfully');

      supabase.auth.getSession().then(function (result) {
        if (result.data && result.data.session) {
          window.userSession = result.data.session;
          window.authUser = result.data.session.user;
          window.sessionUser = result.data.session.user;
        }
      }).catch(function (err) {
        console.warn('[HLM] getSession error (non-fatal):', err);
      });

      supabase.auth.onAuthStateChange(function (event, session) {
        if (session) {
          window.userSession = session;
          window.authUser = session.user;
          window.sessionUser = session.user;
        } else {
          window.userSession = null;
          window.authUser = null;
          window.sessionUser = null;
        }
      });
    } else {
      console.warn('[HLM] window.supabase not found. CDN script may not have loaded.');
    }
  } catch (err) {
    console.error('[HLM] Supabase init error:', err);
  }

  window.authHandlers = {
    async signIn(email, password) {
      if (!supabase) throw new Error('Supabase not initialized. Check browser console (F12) for errors.');
      var result = await supabase.auth.signInWithPassword({ email: email, password: password });
      if (result.error) throw new Error(result.error.message);
      window.userSession = result.data;
      window.authUser = result.data.user;
      window.sessionUser = result.data.user;
      window.location.href = './admin.html';
    },
    async signUp(name, email, password) {
      if (!supabase) throw new Error('Supabase not initialized. Check browser console (F12) for errors.');
      var result = await supabase.auth.signUp({ email: email, password: password });
      if (result.error) throw new Error(result.error.message);
      if (result.data && result.data.user) {
        var login = await supabase.auth.signInWithPassword({ email: email, password: password });
        if (login.error) throw new Error(login.error.message);
        if (login.data && login.data.user) {
          window.userSession = login.data;
          window.authUser = login.data.user;
          window.sessionUser = login.data.user;
          window.location.href = './admin.html';
        }
      }
    }
  };

  window.appHandlers = {
    fundWallet: async function (amount, method) {
      if (!supabase) throw new Error('Supabase not initialized.');
      var user = window.authUser;
      if (!user || !user.id) throw new Error('You must be logged in.');
      var result = await supabase.from('transactions').insert({
        user_id: user.id,
        email: user.email || '',
        amount: parseFloat(amount),
        description: 'Wallet Funding - ' + (typeof method === 'string' ? method.replace('_', ' ') : 'Unknown'),
        status: 'pending',
        created_at: new Date().toISOString(),
        updated_at: new Date().toISOString()
      }).select().single();
      if (result.error) throw new Error(result.error.message);
    },
    submitTicket: async function (message) {
      if (!supabase) throw new Error('Supabase not initialized.');
      var user = window.authUser;
      if (!user || !user.id) throw new Error('You must be logged in.');
      var result = await supabase.from('support_disputes').insert({
        user_id: user.id,
        email: user.email || '',
        message: message,
        status: 'open',
        created_at: new Date().toISOString(),
        updated_at: new Date().toISOString()
      }).select().single();
      if (result.error) throw new Error(result.error.message);
    }
  };

  window.IS_PLACEHOLDER_KEY = IS_PLACEHOLDER_KEY;

  console.log('[HLM] app.js loaded. authHandlers ready.');
})();
