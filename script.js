var SESSION_DURATION_MS = 30 * 60 * 1000;

var $ = function (sel, ctx) { return (ctx || document).querySelector(sel); };
var $$ = function (sel, ctx) { return [].slice.call((ctx || document).querySelectorAll(sel)); };
var formatCurrency = function (n) {
  return Number(n || 0).toLocaleString('en-NG', {
    minimumFractionDigits: 2,
    maximumFractionDigits: 2
  });
};
var formatDate = function (d) {
  return d
    ? new Date(d).toLocaleString('en-NG', {
        day: '2-digit',
        month: 'short',
        year: 'numeric',
        hour: '2-digit',
        minute: '2-digit'
      })
    : '\u2014';
};
var sleep = function (ms) { return new Promise(function (r) { setTimeout(r, ms); }); };
var sanitize = function (str) {
  if (str == null) return '';
  var d = document.createElement('div');
  d.textContent = String(str);
  return d.innerHTML;
};
var sanitizeForLike = function (str) {
  if (str == null) return '';
  return String(str).replace(/[%_]/g, '\\$&');
};

var currentSearchTerm = '';

function showToast(message, type) {
  type = type || 'success';
  var container = document.getElementById('toast-container');
  if (!container) return;
  var el = document.createElement('div');
  el.className = 'toast toast-' + type;
  el.textContent = message;
  container.appendChild(el);
  setTimeout(function () {
    el.style.opacity = '0';
    el.style.transition = 'opacity 0.3s';
    setTimeout(function () { if (el.parentNode) el.remove(); }, 300);
  }, 4000);
}

function showModal(_a) {
  var title = _a.title, message = _a.message, confirmText = _a.confirmText, cancelText = _a.cancelText, variant = _a.variant, onConfirm = _a.onConfirm;
  confirmText = confirmText || 'Confirm';
  cancelText = cancelText || 'Cancel';
  variant = variant || 'danger';
  var container = document.getElementById('modal-container');
  var overlay = document.createElement('div');
  overlay.className = 'modal-overlay';
  var confirmClass = variant === 'danger' ? 'modal-confirm-danger' : 'modal-confirm-accent';
  overlay.innerHTML =
    '<div class="modal-box">' +
      '<div class="modal-title">' + sanitize(title) + '</div>' +
      '<div class="modal-message">' + sanitize(message) + '</div>' +
      '<div class="modal-actions">' +
        '<button class="modal-cancel">' + sanitize(cancelText) + '</button>' +
        '<button class="modal-confirm ' + confirmClass + '">' + sanitize(confirmText) + '</button>' +
      '</div>' +
    '</div>';
  container.appendChild(overlay);
  overlay.querySelector('.modal-cancel').addEventListener('click', function () { overlay.remove(); });
  overlay.querySelector('.modal-confirm').addEventListener('click', function () {
    overlay.remove();
    if (onConfirm) onConfirm();
  });
  overlay.addEventListener('click', function (e) {
    if (e.target === overlay) overlay.remove();
  });
}

function showVaultModal(data) {
  var container = document.getElementById('modal-container');
  var overlay = document.createElement('div');
  overlay.className = 'modal-overlay';
  overlay.innerHTML =
    '<div class="modal-box vault-modal-box">' +
      '<div class="modal-title">&#128274; Delivery Vault Contents</div>' +
      '<div class="modal-message">Secure credential delivery for: <strong>' + sanitize(data.asset_title || '') + '</strong></div>' +
      '<div class="vault-contents">' +
        (data.account_username ? '<div class="vault-field"><span class="vault-field-label">Account Username / Email</span><span class="vault-field-value">' + sanitize(data.account_username) + '</span></div>' : '') +
        (data.account_password ? '<div class="vault-field"><span class="vault-field-label">Account Password</span><span class="vault-field-value vault-pw">' + sanitize(data.account_password) + '</span></div>' : '') +
        (data.recovery_email ? '<div class="vault-field"><span class="vault-field-label">Recovery Email</span><span class="vault-field-value">' + sanitize(data.recovery_email) + '</span></div>' : '') +
        (data.recovery_password ? '<div class="vault-field"><span class="vault-field-label">Recovery Password</span><span class="vault-field-value vault-pw">' + sanitize(data.recovery_password) + '</span></div>' : '') +
        (data.backup_codes ? '<div class="vault-field"><span class="vault-field-label">Backup Codes</span><span class="vault-field-value vault-mono">' + sanitize(data.backup_codes) + '</span></div>' : '') +
        (data.token_strings ? '<div class="vault-field"><span class="vault-field-label">Token Strings</span><span class="vault-field-value vault-mono">' + sanitize(data.token_strings) + '</span></div>' : '') +
        (data.cookie_payloads ? '<div class="vault-field"><span class="vault-field-label">Cookie Payloads</span><span class="vault-field-value vault-mono">' + sanitize(data.cookie_payloads) + '</span></div>' : '') +
        (data.session_data ? '<div class="vault-field"><span class="vault-field-label">Session Data</span><span class="vault-field-value vault-mono">' + sanitize(data.session_data) + '</span></div>' : '') +
        (data.secret_notes ? '<div class="vault-field"><span class="vault-field-label">Secret Notes</span><span class="vault-field-value">' + sanitize(data.secret_notes) + '</span></div>' : '') +
        (data.private_links ? '<div class="vault-field"><span class="vault-field-label">Private Links</span><span class="vault-field-value vault-mono">' + sanitize(data.private_links) + '</span></div>' : '') +
        (data.downloadable_files ? '<div class="vault-field"><span class="vault-field-label">Downloadable Files</span><span class="vault-field-value vault-mono">' + sanitize(data.downloadable_files) + '</span></div>' : '') +
        (data.released_at ? '<div class="vault-field"><span class="vault-field-label">Released</span><span class="vault-field-value">' + sanitize(formatDate(data.released_at)) + '</span></div>' : '') +
      '</div>' +
      '<div class="modal-actions">' +
        '<button class="modal-cancel vault-close-btn">Close</button>' +
      '</div>' +
    '</div>';
  container.appendChild(overlay);
  overlay.querySelector('.vault-close-btn').addEventListener('click', function () { overlay.remove(); });
  overlay.addEventListener('click', function (e) {
    if (e.target === overlay) overlay.remove();
  });
}

function confirmAction(title, message, onConfirm) {
  showModal({ title: title, message: message, variant: 'danger', onConfirm: onConfirm });
}

function redirectToLogin() {
  var sb = window.__supabase || window.supabaseClient;
  if (sb && typeof sb.auth.signOut === 'function') {
    sb.auth.signOut().catch(function(){});
  }
  sessionStorage.clear();
  window.location.href = './market.html';
}

async function checkSession() {
  var flag = sessionStorage.getItem('admin_session_auth');
  var time = sessionStorage.getItem('admin_session_time');
  if (!flag || !time) {
    redirectToLogin();
    return false;
  }
  var elapsed = Date.now() - Number(time);
  if (elapsed >= SESSION_DURATION_MS) {
    sessionStorage.clear();
    redirectToLogin();
    return false;
  }
  var sb = window.__supabase || window.supabaseClient;
  if (!sb) {
    redirectToLogin();
    return false;
  }
  var _s = await sb.auth.getSession();
  if (!_s.data || !_s.data.session) {
    sessionStorage.clear();
    redirectToLogin();
    return false;
  }
  return true;
}

function showUnauthorized(message) {
  document.body.innerHTML = '';
  document.title = '403 Unauthorized';
  var d = document.createElement('div');
  d.className = 'unauthorized-page';
  d.innerHTML =
    '<div class="unauthorized-inner">' +
      '<div class="unauthorized-icon">&#128274;</div>' +
      '<h1 class="unauthorized-title">403 Unauthorized Access</h1>' +
      '<p class="unauthorized-text">' + (message || 'You do not have permission to access this area.') + '</p>' +
      '<p class="unauthorized-redirect">Redirecting to sign in...</p>' +
    '</div>';
  document.body.appendChild(d);
}

function initTabs() {
  $$('.tab-btn').forEach(function (btn) {
    btn.addEventListener('click', function () {
      $$('.tab-btn').forEach(function (b) { b.classList.remove('active'); });
      $$('.tab-content').forEach(function (c) { c.classList.remove('active'); });
      btn.classList.add('active');
      var tab = document.getElementById('tab-' + btn.dataset.tab);
      if (tab) tab.classList.add('active');
    });
  });
}

/* ============================================================
   DIGITAL LISTINGS MODULE
   ============================================================ */
function initDigitalListingsModule() {
  var listingForm = document.getElementById('listing-form');
  if (!listingForm) return;

  listingForm.addEventListener('submit', async function (e) {
    e.preventDefault();
    if (!await checkSession()) return;

    var btn = document.getElementById('ast-submit-btn');
    var text = document.getElementById('ast-submit-text');
    var spinner = document.getElementById('ast-spinner');
    btn.disabled = true;
    text.textContent = 'Publishing...';
    spinner.classList.remove('hidden');

    try {
      var now = new Date().toISOString();

      var platform = document.getElementById('ast-platform').value;
      if (!platform) { showToast('Please select a platform.', 'warning'); btn.disabled = false; text.textContent = 'Publish Listing'; spinner.classList.add('hidden'); return; }

      var listingPayload = {
        platform: platform,
        title: document.getElementById('ast-title').value.trim(),
        price: parseFloat(document.getElementById('ast-price').value) || 0,
        preview_image: document.getElementById('ast-image').value.trim() || null,
        description: document.getElementById('ast-description').value.trim() || null,
        account_age: document.getElementById('ast-account-age').value.trim() || null,
        followers_count: document.getElementById('ast-followers').value.trim() || null,
        likes_count: document.getElementById('ast-likes').value.trim() || null,
        engagement_rate: document.getElementById('ast-engagement').value.trim() || null,
        monetization_status: document.getElementById('ast-monetization').value || null,
        can_create_pages: document.getElementById('ast-can-pages').value || null,
        region: document.getElementById('ast-region').value.trim() || null,
        linked_email_status: document.getElementById('ast-email-status').value || null,
        recovery_status: document.getElementById('ast-recovery-status').value || null,
        listing_status: 'available',
        account_username: document.getElementById('ast-account-username').value.trim() || null,
        account_password: document.getElementById('ast-account-password').value.trim() || null,
        recovery_email: document.getElementById('ast-recovery-email').value.trim() || null,
        recovery_password: document.getElementById('ast-recovery-password').value.trim() || null,
        backup_codes: document.getElementById('ast-backup-codes').value.trim() || null,
        token_strings: document.getElementById('ast-token-strings').value.trim() || null,
        cookie_payloads: document.getElementById('ast-cookie-payloads').value.trim() || null,
        session_data: document.getElementById('ast-session-data').value.trim() || null,
        private_links: document.getElementById('ast-private-links').value.trim() || null,
        secret_notes: document.getElementById('ast-secret-notes').value.trim() || null,
        created_at: now,
        updated_at: now
      };

      var _r = await supabaseClient.from('digital_listings').insert(listingPayload).select().single();
      if (_r.error) throw _r.error;

      showToast('Listing published successfully! Credentials stored securely.', 'success');
      listingForm.reset();
      loadListings();
    } catch (err) {
      showToast(err.message || 'Failed to publish listing', 'error');
    } finally {
      btn.disabled = false;
      text.textContent = 'Publish Listing';
      spinner.classList.add('hidden');
    }
  });

  loadListings();
}

async function loadListings() {
  var tbody = document.getElementById('listings-tbody');
  if (!tbody) return;
  tbody.innerHTML = '<tr><td colspan="8" class="empty-state">Loading listings...</td></tr>';
  try {
    var _d = await supabaseClient
      .from('digital_listings')
      .select('id, platform, title, price, preview_image, description, listing_status, created_at, updated_at')
      .order('created_at', { ascending: false });
    if (_d.error) throw _d.error;
    var listings = _d.data;

    if (!listings || listings.length === 0) {
      tbody.innerHTML = '<tr><td colspan="8" class="empty-state">No listings yet. Create your first digital listing above.</td></tr>';
      return;
    }

    tbody.innerHTML = '';
    for (var i = 0; i < listings.length; i++) {
      var a = listings[i];

      var statusLabels = {
        available: 'Available',
        reserved: 'Reserved',
        pending_payment: 'Pending Payment',
        pending_approval: 'Pending Approval',
        sold: 'Sold',
        delivered: 'Delivered',
        locked: 'Locked'
      };
      var statusClasses = {
        available: 'badge-active',
        reserved: 'badge-open',
        pending_payment: 'badge-open',
        pending_approval: 'badge-open',
        sold: 'badge-suspended',
        delivered: 'badge-active',
        locked: 'badge-suspended'
      };
      var label = statusLabels[a.listing_status] || a.listing_status.charAt(0).toUpperCase() + a.listing_status.slice(1);
      var cls = statusClasses[a.listing_status] || 'badge-suspended';

      var vaultStatus = '';
      try {
        var _v = await supabaseClient.from('delivery_vault').select('id, status').eq('listing_id', a.id);
        if (_v.data && _v.data.length > 0) {
          vaultStatus = _v.data[0].status === 'released' ? '<span class="badge badge-active">Released</span>' : '<span class="badge badge-open">Locked</span>';
        } else {
          vaultStatus = '<span class="text-slate-400" style="font-size:0.75rem;">Not Released</span>';
        }
      } catch (_) {
        vaultStatus = '<span class="text-slate-400" style="font-size:0.75rem;">\u2014</span>';
      }

      var tr = document.createElement('tr');
      tr.innerHTML =
        '<td class="text-xs text-slate-500 font-mono">#' + a.id + '</td>' +
        '<td class="text-slate-900" style="font-weight:500;">' + sanitize(a.title) + '</td>' +
        '<td class="text-slate-600">' + sanitize(a.platform) + '</td>' +
        '<td class="text-slate-900">\u20A6' + formatCurrency(a.price) + '</td>' +
        '<td><span class="badge ' + cls + '">' + label + '</span></td>' +
        '<td>' + vaultStatus + '</td>' +
        '<td class="text-xs text-slate-500">' + formatDate(a.created_at) + '</td>' +
        '<td>' +
          '<button class="btn btn-sm btn-outline delete-listing-btn" data-id="' + a.id + '" style="color:var(--danger-600);border-color:var(--danger-200);">Delete</button>' +
        '</td>';
      tbody.appendChild(tr);
    }

    $$('.delete-listing-btn', tbody).forEach(function (btn) {
      btn.addEventListener('click', async function () {
        if (!await checkSession()) return;
        confirmAction('Delete Listing', 'Are you sure you want to delete this listing and its vault data? This cannot be undone.', async function () {
          var id = btn.dataset.id;
          try {
            var _delVault = await supabaseClient.from('delivery_vault').delete().eq('listing_id', id);
            var _del = await supabaseClient.from('digital_listings').delete().eq('id', id);
            if (_del.error) throw _del.error;
            showToast('Listing deleted.', 'warning');
            loadListings();
          } catch (err) {
            showToast(err.message || 'Failed to delete', 'error');
          }
        });
      });
    });
  } catch (err) {
    tbody.innerHTML = '<tr><td colspan="8" class="empty-state" style="color:var(--danger-600)">Error: ' + sanitize(err && err.message ? err.message : String(err)) + '</td></tr>';
  }
}

/* ============================================================
   PURCHASES MODULE
   ============================================================ */
var purchaseFilter = 'pending';

async function loadPurchases(filter) {
  if (!await checkSession()) return;
  filter = filter || purchaseFilter;
  purchaseFilter = filter;

  var tbody = document.getElementById('purchases-tbody');
  if (!tbody) return;
  tbody.innerHTML = '<tr><td colspan="7" class="empty-state">Loading purchases...</td></tr>';

  $$('.filter-btn').forEach(function (b) {
    b.classList.toggle('active', b.dataset.filter === filter);
  });

  try {
    var query = supabaseClient
      .from('transactions')
      .select('*')
      .order('created_at', { ascending: false });

    if (filter !== 'all') {
      query = query.eq('status', filter);
    }

    var _d = await query;
    if (_d.error) throw _d.error;
    var purchases = _d.data;

    if (!purchases || purchases.length === 0) {
      tbody.innerHTML = '<tr><td colspan="7" class="empty-state">No ' + (filter === 'all' ? '' : filter + ' ') + 'purchases found.</td></tr>';
      return;
    }

    tbody.innerHTML = '';
    for (var i = 0; i < purchases.length; i++) {
      var tx = purchases[i];
      var isFunding = tx.description && tx.description.indexOf('Wallet Funding') !== -1;

      var assetTitle, buyerLabel;

      if (isFunding) {
        assetTitle = 'Wallet Funding';
        buyerLabel = sanitize(tx.email || '');
        try {
          var _fu = await supabaseClient.from('profiles').select('email').eq('id', tx.user_id).maybeSingle();
          if (_fu.data && _fu.data.email) buyerLabel = sanitize(_fu.data.email);
        } catch (_) {}
      } else {
        assetTitle = tx.listing_id ? 'Asset #' + tx.listing_id : 'Unknown';
        try {
          var _a = await supabaseClient.from('digital_listings').select('title').eq('id', tx.listing_id).maybeSingle();
          if (_a.data && _a.data.title) assetTitle = _a.data.title;
        } catch (_) {}

        buyerLabel = sanitize(tx.buyer_id || '');
        try {
          var _p = await supabaseClient.from('profiles').select('email').eq('id', tx.buyer_id).maybeSingle();
          if (_p.data && _p.data.email) buyerLabel = sanitize(_p.data.email);
        } catch (_) {}
      }

      var statusBadge = tx.status === 'pending'
        ? '<span class="badge badge-open">Pending</span>'
        : tx.status === 'approved'
          ? '<span class="badge badge-active">Approved</span>'
          : '<span class="badge badge-suspended">' + sanitize(tx.status.charAt(0).toUpperCase() + tx.status.slice(1)) + '</span>';

      var actionsHtml = '';
      if (tx.status === 'pending') {
        if (isFunding) {
          actionsHtml =
            '<button class="funding-approve btn btn-sm btn-accent" data-id="' + tx.id + '">Approve</button> ' +
            '<button class="funding-reject btn btn-sm btn-danger" data-id="' + tx.id + '">Reject</button>';
        } else {
          actionsHtml =
            '<button class="purchase-approve btn btn-sm btn-accent" data-id="' + tx.id + '" data-listing="' + (tx.listing_id || '') + '" data-buyer="' + (tx.buyer_id || '') + '">Approve</button> ' +
            '<button class="purchase-reject btn btn-sm btn-danger" data-id="' + tx.id + '">Reject</button>';
        }
      } else if (tx.status === 'approved') {
        actionsHtml = '<span style="font-size:0.75rem;color:var(--accent-600);">\u2713 ' + (isFunding ? 'Approved' : 'Delivered') + '</span>';
      } else {
        actionsHtml = '<span style="font-size:0.75rem;color:var(--slate-400);">\u2014</span>';
      }

      var tr = document.createElement('tr');
      tr.innerHTML =
        '<td class="text-slate-900" style="font-weight:500;">' + sanitize(assetTitle) + '</td>' +
        '<td class="text-slate-600">' + buyerLabel + '</td>' +
        '<td class="text-slate-900">\u20A6' + formatCurrency(tx.amount) + '</td>' +
        '<td class="text-slate-500 text-xs truncate" title="' + sanitize(tx.reference || '\u2014') + '">' + sanitize(tx.reference || '\u2014') + '</td>' +
        '<td class="text-slate-500 text-xs">' + formatDate(tx.created_at) + '</td>' +
        '<td>' + statusBadge + '</td>' +
        '<td>' + actionsHtml + '</td>';
      tbody.appendChild(tr);
    }

    /* ─── Purchase approve handler ─── */
    $$('.purchase-approve', tbody).forEach(function (btn) {
      btn.addEventListener('click', async function () {
        if (!await checkSession()) return;
        confirmAction('Approve Purchase', 'Approve this purchase? The delivery vault will be released to the buyer and the asset will be marked as sold.', async function () {
          btn.disabled = true;
          btn.textContent = '...';
          try {
            var now = new Date().toISOString();
            var txId = btn.dataset.id;
            var listingId = btn.dataset.listing;
            var buyerId = btn.dataset.buyer;

            var _tx = await supabaseClient
              .from('transactions')
              .update({ status: 'approved', approved_at: now, updated_at: now })
              .eq('id', txId);
            if (_tx.error) throw _tx.error;

            var listingIdInt = parseInt(listingId);
            var txIdInt = parseInt(txId);
            var _existing = await supabaseClient
              .from('delivery_vault')
              .select('id')
              .eq('listing_id', listingIdInt);
            if (_existing.error) throw _existing.error;
            var _vault;
            if (_existing.data && _existing.data.length > 0) {
              _vault = await supabaseClient
                .from('delivery_vault')
                .update({
                  buyer_id: buyerId,
                  transaction_id: txIdInt,
                  status: 'released',
                  released_at: now,
                  updated_at: now
                })
                .eq('id', _existing.data[0].id);
            } else {
              _vault = await supabaseClient
                .from('delivery_vault')
                .insert({
                  listing_id: listingIdInt,
                  buyer_id: buyerId,
                  transaction_id: txIdInt,
                  status: 'released',
                  released_at: now,
                  updated_at: now
                });
            }
            if (_vault.error) throw _vault.error;

            var _asset = await supabaseClient
              .from('digital_listings')
              .update({ listing_status: 'sold', updated_at: now })
              .eq('id', listingId);
            if (_asset.error) throw _asset.error;

            showToast('Purchase approved! Delivery vault released to buyer.', 'success');
            loadPurchases(purchaseFilter);
          } catch (err) {
            showToast(err.message || 'Approval failed', 'error');
            btn.disabled = false;
            btn.textContent = 'Approve';
          }
        });
      });
    });

    /* ─── Wallet funding approve handler ─── */
    $$('.funding-approve', tbody).forEach(function (btn) {
      btn.addEventListener('click', async function () {
        if (!await checkSession()) return;
        confirmAction('Approve Funding', 'Approve this wallet funding request? The amount will be credited to the user\'s wallet.', async function () {
          btn.disabled = true;
          btn.textContent = '...';
          try {
            var txId = btn.dataset.id;
            var result = await supabaseClient.rpc('approve_wallet_funding', {
              p_transaction_id: parseInt(txId)
            });
            if (result.error) throw result.error;
            showToast('Wallet funding approved! Balance credited.', 'success');
            loadPurchases(purchaseFilter);
          } catch (err) {
            showToast(err.message || 'Approval failed', 'error');
            btn.disabled = false;
            btn.textContent = 'Approve';
          }
        });
      });
    });

    /* ─── Reject handler (both purchase and funding) ─── */
    $$('.purchase-reject, .funding-reject', tbody).forEach(function (btn) {
      btn.addEventListener('click', async function () {
        if (!await checkSession()) return;
        confirmAction('Reject Request', 'Reject this request?', async function () {
          btn.disabled = true;
          btn.textContent = '...';
          try {
            var _r = await supabaseClient
              .from('transactions')
              .update({ status: 'rejected', updated_at: new Date().toISOString() })
              .eq('id', btn.dataset.id);
            if (_r.error) throw _r.error;
            showToast('Request rejected.', 'warning');
            loadPurchases(purchaseFilter);
          } catch (err) {
            showToast(err.message || 'Failed to reject', 'error');
            btn.disabled = false;
            btn.textContent = 'Reject';
          }
        });
      });
    });
  } catch (err) {
    tbody.innerHTML = '<tr><td colspan="7" class="empty-state" style="color:var(--danger-600)">Error: ' + sanitize(err && err.message ? err.message : String(err)) + '</td></tr>';
  }
}

function initPurchasesModule() {
  $$('.filter-btn').forEach(function (btn) {
    btn.addEventListener('click', function () {
      loadPurchases(btn.dataset.filter);
    });
  });
  loadPurchases('pending');
}

/* ============================================================
   DELIVERY VAULT MODULE (release tracking)
   ============================================================ */
async function loadVault() {
  if (!await checkSession()) return;
  var tbody = document.getElementById('vault-tbody');
  if (!tbody) return;
  tbody.innerHTML = '<tr><td colspan="5" class="empty-state">Loading vault...</td></tr>';
  try {
    var _v = await supabaseClient
      .from('delivery_vault')
      .select('*')
      .order('created_at', { ascending: false });
    if (_v.error) throw _v.error;
    var vaults = _v.data;

    if (!vaults || vaults.length === 0) {
      tbody.innerHTML = '<tr><td colspan="5" class="empty-state">No delivery vault entries.</td></tr>';
      return;
    }

    tbody.innerHTML = '';
    for (var i = 0; i < vaults.length; i++) {
      var v = vaults[i];

      var assetTitle = 'Listing #' + v.listing_id;
      try {
        var _a = await supabaseClient.from('digital_listings').select('title').eq('id', v.listing_id).maybeSingle();
        if (_a.data && _a.data.title) assetTitle = _a.data.title;
      } catch (_) {}

      var buyerLabel = v.buyer_id ? (v.buyer_id).slice(0, 12) + '...' : '\u2014';
      if (v.buyer_id) {
        try {
          var _p = await supabaseClient.from('profiles').select('email').eq('id', v.buyer_id).maybeSingle();
          if (_p.data && _p.data.email) buyerLabel = sanitize(_p.data.email);
        } catch (_) {}
      }

      var statusBadge = v.status === 'released'
        ? '<span class="badge badge-active">Released</span>'
        : '<span class="badge badge-open">Locked</span>';

      var tr = document.createElement('tr');
      tr.innerHTML =
        '<td class="text-slate-900" style="font-weight:500;">' + sanitize(assetTitle) + '</td>' +
        '<td class="text-slate-600 text-xs">' + buyerLabel + '</td>' +
        '<td>' + statusBadge + '</td>' +
        '<td class="text-slate-500 text-xs">' + formatDate(v.released_at || v.created_at) + '</td>' +
        '<td>' +
          '<button class="vault-view-btn btn btn-sm btn-outline" data-id="' + v.id + '" data-listing="' + v.listing_id + '">View Credentials</button>' +
        '</td>';
      tbody.appendChild(tr);
    }

    $$('.vault-view-btn', tbody).forEach(function (btn) {
      btn.addEventListener('click', async function () {
        if (!await checkSession()) return;
        try {
          var listingId = btn.dataset.listing;

          var _listing = await supabaseClient
            .from('digital_listings')
            .select('id, title, account_username, account_password, recovery_email, recovery_password, backup_codes, token_strings, cookie_payloads, session_data, private_links, secret_notes')
            .eq('id', listingId)
            .single();
          if (_listing.error) throw _listing.error;

          var listingData = _listing.data;
          var hasCredentials = listingData.account_username || listingData.account_password ||
            listingData.recovery_email || listingData.recovery_password ||
            listingData.backup_codes || listingData.token_strings ||
            listingData.cookie_payloads || listingData.session_data ||
            listingData.private_links || listingData.secret_notes;

          if (!hasCredentials) {
            showToast('No credentials stored for this listing.', 'warning');
            return;
          }

          var _v = await supabaseClient.from('delivery_vault').select('released_at').eq('listing_id', listingId);

          showVaultModal(Object.assign({}, listingData, {
            asset_title: listingData.title,
            released_at: _v.data && _v.data.length > 0 ? _v.data[0].released_at : null
          }));
        } catch (err) {
          showToast(err.message || 'Failed to load vault data', 'error');
        }
      });
    });
  } catch (err) {
    tbody.innerHTML = '<tr><td colspan="5" class="empty-state" style="color:var(--danger-600)">Error: ' + sanitize(err && err.message ? err.message : String(err)) + '</td></tr>';
  }
}


/* ============================================================
   DISPUTES MODULE
   ============================================================ */
async function loadDisputes() {
  if (!await checkSession()) return;
  var container = document.getElementById('disputes-container');
  if (!container) return;
  container.innerHTML = '<p class="empty-state">Loading disputes...</p>';
  try {
    var _j = await supabaseClient
      .from('support_disputes')
      .select('*')
      .eq('status', 'open')
      .order('created_at', { ascending: true });
    if (_j.error) throw _j.error;
    var disputes = _j.data;

    if (!disputes || disputes.length === 0) {
      container.innerHTML = '<p class="empty-state">No open disputes or support requests.</p>';
      return;
    }

    container.innerHTML = '';
    for (var i = 0; i < disputes.length; i++) {
      var d = disputes[i];
      var userLabel = sanitize(d.user_id || 'Unknown');
      if (d.email) {
        userLabel = sanitize(d.email);
      } else if (d.user_id) {
        try {
          var _k = await supabaseClient.from('profiles').select('email').eq('id', d.user_id).maybeSingle();
          if (_k.data && _k.data.email) userLabel = sanitize(_k.data.email);
        } catch (_) {}
      }

      var card = document.createElement('div');
      card.className = 'ticket-card';
      var subjectLine = d.subject ? '<div style="font-weight:600;font-size:0.875rem;margin-bottom:0.375rem;">' + sanitize(d.subject) + '</div>' : '';
      card.innerHTML =
        '<div class="ticket-header">' +
          '<div>' +
            '<span class="ticket-from">From: ' + userLabel + '</span>' +
            (d.transaction_id ? '<span class="ticket-date" style="margin-left:0.75rem;">Tx #' + d.transaction_id + '</span>' : '') +
            '<span class="ticket-date">' + formatDate(d.created_at) + '</span>' +
          '</div>' +
          '<span class="badge badge-open">Open</span>' +
        '</div>' +
        subjectLine +
        '<div class="ticket-query">' + sanitize(d.message || '') + '</div>' +
        '<div class="ticket-reply-area">' +
          '<textarea class="ticket-reply-input" rows="2" placeholder="Type your reply..."></textarea>' +
          '<button class="dispute-resolve btn btn-md btn-accent" data-id="' + d.id + '">Resolve & Reply</button>' +
        '</div>';
      container.appendChild(card);
    }

    $$('.dispute-resolve', container).forEach(function (btn) {
      btn.addEventListener('click', async function () {
        if (!await checkSession()) return;
        var card = btn.closest('.ticket-card');
        var replyEl = card.querySelector('.ticket-reply-input');
        var reply = replyEl.value.trim();
        if (!reply) { showToast('Please enter a reply message.', 'warning'); return; }

        btn.disabled = true;
        btn.textContent = 'Resolving...';
        try {
          var _l = await supabaseClient
            .from('support_disputes')
            .update({
              status: 'resolved',
              admin_response: reply,
              updated_at: new Date().toISOString()
            })
            .eq('id', btn.dataset.id);
          if (_l.error) throw _l.error;
          showToast('Dispute resolved and reply sent.', 'success');
          loadDisputes();
        } catch (err) {
          showToast(err.message || 'Failed to resolve dispute', 'error');
          btn.disabled = false;
          btn.textContent = 'Resolve & Reply';
        }
      });
    });
  } catch (err) {
    container.innerHTML = '<p class="empty-state" style="color:var(--danger-600)">Error: ' + sanitize(err && err.message ? err.message : String(err)) + '</p>';
  }
}

/* ============================================================
   CONFIG MODULE
   ============================================================ */
async function loadConfig() {
  try {
    var _m = await supabaseClient
      .from('system_config')
      .select('*')
      .limit(1)
      .maybeSingle();
    if (_m.error && _m.error.code !== 'PGRST116') throw _m.error;
    if (_m.data) {
      var d = _m.data;
      var bankNameEl = document.getElementById('cfg-bank-name');
      var acctNumEl = document.getElementById('cfg-account-number');
      var holderEl = document.getElementById('cfg-holder-name');
      var walletEl = document.getElementById('cfg-crypto-wallet');
      if (bankNameEl) bankNameEl.value = d.bank_name || '';
      if (acctNumEl) acctNumEl.value = d.account_number || '';
      if (holderEl) holderEl.value = d.account_holder_name || '';
      if (walletEl) walletEl.value = d.crypto_wallet_address || '';
    }
  } catch (err) {
    console.error('Load config error:', err);
  }
}

function initConfigModule() {
  loadConfig();

  var configForm = document.getElementById('config-form');
  if (!configForm) return;

  configForm.addEventListener('submit', async function (e) {
    e.preventDefault();
    if (!await checkSession()) return;
    var btn = document.getElementById('config-submit-btn');
    var text = document.getElementById('config-submit-text');
    var spinner = document.getElementById('config-spinner');
    btn.disabled = true;
    text.textContent = 'Saving...';
    spinner.classList.remove('hidden');

    try {
      var now = new Date().toISOString();
      var payload = {
        bank_name: document.getElementById('cfg-bank-name').value.trim() || null,
        account_number: document.getElementById('cfg-account-number').value.trim() || null,
        account_holder_name: document.getElementById('cfg-holder-name').value.trim() || null,
        crypto_wallet_address: document.getElementById('cfg-crypto-wallet').value.trim() || null,
        updated_at: now
      };

      var _n = await supabaseClient
        .from('system_config')
        .select('id')
        .limit(1)
        .maybeSingle();
      if (_n.error && _n.error.code !== 'PGRST116') throw _n.error;
      var existing = _n.data;

      if (existing) {
        var _o = await supabaseClient.from('system_config').update(payload).eq('id', existing.id);
        if (_o.error) throw _o.error;
      } else {
        var insertPayload = Object.assign({}, payload, { created_at: now, updated_at: now });
        var _p = await supabaseClient.from('system_config').insert(insertPayload);
        if (_p.error) throw _p.error;
      }

      showToast('Gateway configuration saved successfully!', 'success');
    } catch (err) {
      showToast(err.message || 'Failed to save configuration', 'error');
    } finally {
      btn.disabled = false;
      text.textContent = 'Save Configuration';
      spinner.classList.add('hidden');
    }
  });
}

/* ============================================================
   USERS MODULE
   ============================================================ */
async function loadUsers(searchTerm) {
  if (!await checkSession()) return;
  searchTerm = searchTerm || '';
  currentSearchTerm = searchTerm;
  var tbody = document.getElementById('users-tbody');
  if (!tbody) return;
  tbody.innerHTML = '<tr><td colspan="6" class="empty-state">Loading users...</td></tr>';
  try {
    var usersData, usersError;

    try {
      var query = supabaseClient.from('profiles').select('*');
      if (searchTerm) {
        query = query.or('email.ilike.%' + sanitizeForLike(searchTerm) + '%,id.ilike.%' + sanitizeForLike(searchTerm) + '%');
      }
      var _q = await query.order('created_at', { ascending: false });
      usersData = _q.data;
      usersError = _q.error;

      if (usersError) {
        var errMsg = usersError.message || '';
        if (errMsg.indexOf('does not exist') !== -1 && errMsg.indexOf('created_at') !== -1) {
          var fallbackQuery = supabaseClient.from('profiles').select('*');
          if (searchTerm) {
            fallbackQuery = fallbackQuery.or('email.ilike.%' + sanitizeForLike(searchTerm) + '%,id.ilike.%' + sanitizeForLike(searchTerm) + '%');
          }
          var _q2 = await fallbackQuery;
          usersData = _q2.data;
          usersError = _q2.error;
        }
      }
    } catch (sortErr) {
      var fallbackQuery = supabaseClient.from('profiles').select('*');
      if (searchTerm) {
        fallbackQuery = fallbackQuery.or('email.ilike.%' + sanitizeForLike(searchTerm) + '%,id.ilike.%' + sanitizeForLike(searchTerm) + '%');
      }
      var _q2 = await fallbackQuery;
      usersData = _q2.data;
      usersError = _q2.error;
    }

    if (usersError) throw usersError;

    if (!usersData || usersData.length === 0) {
      tbody.innerHTML = '<tr><td colspan="6" class="empty-state">No users found.</td></tr>';
      return;
    }

    tbody.innerHTML = '';
    for (var i = 0; i < usersData.length; i++) {
      var user = usersData[i];
      var isBanned = user.is_banned === true;
      var tr = document.createElement('tr');
      tr.innerHTML =
        '<td class="text-xs text-slate-500 font-mono truncate" title="' + sanitize(user.id) + '">' + sanitize((user.id || '').slice(0, 12)) + '...</td>' +
        '<td class="text-slate-900">' + sanitize(user.full_name || '\u2014') + '</td>' +
        '<td class="text-slate-600">' + sanitize(user.email || '\u2014') + '</td>' +
        '<td class="text-slate-900">\u20A6' + formatCurrency(user.wallet_balance) + '</td>' +
        '<td>' + (isBanned ? '<span class="badge badge-suspended">Suspended</span>' : '<span class="badge badge-active">Active</span>') + '</td>' +
        '<td>' + (isBanned
          ? '<button class="user-lift btn btn-sm btn-accent" data-id="' + user.id + '">Lift Suspension</button>'
          : '<button class="user-suspend btn btn-sm btn-danger" data-id="' + user.id + '">Suspend</button>') +
        '</td>';
      tbody.appendChild(tr);
    }

    $$('.user-suspend', tbody).forEach(function (btn) {
      btn.addEventListener('click', function () {
        if (!await checkSession()) return;
        confirmAction('Suspend User', 'Are you sure you want to suspend this user account?', async function () {
          try {
            var _r = await supabaseClient.from('profiles').update({ is_banned: true, updated_at: new Date().toISOString() }).eq('id', btn.dataset.id);
            if (_r.error) throw _r.error;
            showToast('User account suspended.', 'warning');
            loadUsers(currentSearchTerm);
          } catch (err) {
            showToast(err.message || 'Failed', 'error');
          }
        });
      });
    });

    $$('.user-lift', tbody).forEach(function (btn) {
      btn.addEventListener('click', function () {
        if (!await checkSession()) return;
        confirmAction('Lift Suspension', 'Restore this user\'s access?', async function () {
          try {
            var _s = await supabaseClient.from('profiles').update({ is_banned: false, updated_at: new Date().toISOString() }).eq('id', btn.dataset.id);
            if (_s.error) throw _s.error;
            showToast('Suspension lifted.', 'success');
            loadUsers(currentSearchTerm);
          } catch (err) {
            showToast(err.message || 'Failed', 'error');
          }
        });
      });
    });
  } catch (err) {
    tbody.innerHTML = '<tr><td colspan="6" class="empty-state" style="color:var(--danger-600)">Error: ' + sanitize(err && err.message ? err.message : String(err)) + '</td></tr>';
  }
}

function initUsersModule() {
  loadUsers('');

  var searchBtn = document.getElementById('user-search-btn');
  var searchInput = document.getElementById('user-search-input');

  if (searchBtn) {
    searchBtn.addEventListener('click', function () {
      if (!await checkSession()) return;
      var term = searchInput ? searchInput.value.trim() : '';
      loadUsers(term || '');
    });
  }

  if (searchInput) {
    searchInput.addEventListener('keydown', function (e) {
      if (e.key === 'Enter') {
        if (!await checkSession()) return;
        var term = e.target.value.trim();
        loadUsers(term || '');
      }
    });
  }
}

/* ============================================================
   PURCHASE LOGS
   ============================================================ */
async function sendPurchaseLog(data) {
  try {
    var payload = {
      action_type: data.action_type,
      message: data.message || null,
      product_id: data.product_id || null,
      product_name: data.product_name || null,
      buyer_email: data.buyer_email || null,
      amount: data.amount != null ? Number(data.amount) : null,
      status: data.status || 'pending',
      created_at: new Date().toISOString()
    };
    var _r = await supabaseClient.from('purchase_logs').insert(payload);
    if (_r.error) throw _r.error;
  } catch (err) {
    console.error('sendPurchaseLog error:', err);
  }
}

function formatLogBadge(status) {
  var map = {
    completed: 'badge-active',
    pending: 'badge-open',
    failed: 'badge-suspended',
    refunded: 'badge-suspended'
  };
  var cls = map[status] || 'badge-open';
  return '<span class="badge ' + cls + '">' + sanitize(status ? status.charAt(0).toUpperCase() + status.slice(1) : 'Unknown') + '</span>';
}

/* ============================================================
   LOGOUT
   ============================================================ */
function initLogout() {
  var logoutBtn = document.getElementById('logout-btn');
  if (!logoutBtn) return;
  logoutBtn.addEventListener('click', async function () {
    await supabaseClient.auth.signOut();
    sessionStorage.clear();
    window.location.href = './market.html';
  });
}

/* ============================================================
   BOOTSTRAP
   ============================================================ */
document.addEventListener('DOMContentLoaded', async function () {
  var _s = await supabaseClient.auth.getSession();
  if (_s.data && _s.data.session) {
    var flag = sessionStorage.getItem('admin_session_auth');
    if (!flag) {
      sessionStorage.setItem('admin_session_auth', 'true');
      sessionStorage.setItem('admin_session_time', Date.now());
    }
  }

  if (!await checkSession()) return;

  var emailDisplay = document.getElementById('admin-email-display');
  if (emailDisplay) {
    if (_s.data && _s.data.session) {
      var _p = await supabaseClient.from('profiles').select('full_name').eq('id', _s.data.session.user.id).maybeSingle();
      emailDisplay.textContent = _p.data && _p.data.full_name ? _p.data.full_name : _s.data.session.user.email;
    } else {
      emailDisplay.textContent = 'admin';
    }
  }

  var appEl = document.getElementById('app');
  if (appEl) appEl.classList.remove('hidden');

  initTabs();
  initDigitalListingsModule();
  initPurchasesModule();
  loadVault();
  initConfigModule();
  initUsersModule();
  initLogout();

  loadDisputes();
});
