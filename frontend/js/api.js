(() => {
  const API_BASE = "http://localhost:8080";
  const TOKEN_KEY = "omniai_token";
  const USER_KEY = "omniai_user";

  function getToken() {
    return sessionStorage.getItem(TOKEN_KEY);
  }

  function getUser() {
    try {
      return JSON.parse(sessionStorage.getItem(USER_KEY) || "null");
    } catch {
      clearSession();
      return null;
    }
  }

  function setSession(auth) {
    sessionStorage.setItem(TOKEN_KEY, auth.token);
    sessionStorage.setItem(USER_KEY, JSON.stringify({
      name: auth.name,
      email: auth.email,
      role: auth.role
    }));
  }

  function clearSession() {
    sessionStorage.removeItem(TOKEN_KEY);
    sessionStorage.removeItem(USER_KEY);
  }

  async function request(path, options = {}) {
    const { auth = true, ...fetchOptions } = options;
    const headers = new Headers(fetchOptions.headers || {});
    if (fetchOptions.body && !headers.has("Content-Type")) {
      headers.set("Content-Type", "application/json");
    }
    const token = auth ? getToken() : null;
    if (token) {
      headers.set("Authorization", `Bearer ${token}`);
    }
    const response = await fetch(`${API_BASE}${path}`, { ...fetchOptions, headers });
    if (!response.ok) {
      if (response.status === 401) {
        clearSession();
      }
      let message = `Request failed (${response.status}).`;
      try {
        const body = await response.json();
        if (typeof body.message === "string" && body.message.trim()) {
          message = body.message;
        }
      } catch {
        // Keep the generic response when the server does not return JSON.
      }
      throw new Error(message);
    }
    if (response.status === 204) {
      return null;
    }
    return response.json();
  }

  function showMessage(element, text, isError = false) {
    if (!element) return;
    element.textContent = text;
    element.classList.toggle("error", isError);
  }

  function requireRole(role) {
    const user = getUser();
    if (!getToken() || !user || (role && user.role !== role)) {
      window.location.replace("login.html");
      return false;
    }
    return true;
  }

  function renderUserName() {
    const target = document.getElementById("user-name");
    const user = getUser();
    if (target && user) target.textContent = user.name;
  }

  document.addEventListener("click", event => {
    if (event.target.closest("[data-logout]")) {
      clearSession();
      window.location.assign("../index.html");
    }
  });

  window.Omniai = {
    request,
    setSession,
    getUser,
    clearSession,
    showMessage,
    requireRole,
    renderUserName
  };
})();