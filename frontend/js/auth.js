document.addEventListener("DOMContentLoaded", () => {
  const registerForm = document.getElementById("register-form");
  const loginForm = document.getElementById("login-form");
  const message = document.getElementById("form-message");

  if (registerForm) {
    registerForm.addEventListener("submit", async event => {
      event.preventDefault();
      const values = new FormData(registerForm);
      const button = registerForm.querySelector("button[type=submit]");
      button.disabled = true;
      Omniai.showMessage(message, "Creating your account…");
      try {
        await Omniai.request("/api/auth/register", {
          method: "POST",
          body: JSON.stringify({
            name: values.get("name"),
            email: values.get("email"),
            password: values.get("password")
          })
        });
        registerForm.reset();
        Omniai.showMessage(message, "Account created. You can now sign in.");
      } catch (error) {
        Omniai.showMessage(message, error.message, true);
      } finally {
        button.disabled = false;
      }
    });
  }

  if (loginForm) {
    loginForm.addEventListener("submit", async event => {
      event.preventDefault();
      const values = new FormData(loginForm);
      const button = loginForm.querySelector("button[type=submit]");
      button.disabled = true;
      Omniai.showMessage(message, "Signing you in…");
      try {
        const auth = await Omniai.request("/api/auth/login", {
          method: "POST",
          body: JSON.stringify({
            email: values.get("email"),
            password: values.get("password")
          })
        });
        Omniai.setSession(auth);
        window.location.assign(auth.role === "ADMIN" ? "admin-dashboard.html" : "villager-dashboard.html");
      } catch (error) {
        Omniai.showMessage(message, error.message, true);
      } finally {
        button.disabled = false;
      }
    });
  }
});