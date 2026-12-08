from locust import HttpUser, task, between
class UniversityPortalUser(HttpUser):
    wait_time = between(1, 3)
    @task(3)
    def open_home(self):
        self.client.get("/", name="Home")
    @task(2)
    def open_login(self):
        self.client.get("/login", name="Login")
    @task(1)
    def open_register(self):
        self.client.get("/register", name="Register")
    @task(2)
    def open_student_dashboard(self):
        self.client.get(
            "/student",
            name="Student dashboard"
        )
    @task(2)
    def open_teacher_dashboard(self):
        self.client.get(
            "/teacher",
            name="Teacher dashboard"
        )
    @task(1)
    def open_admin_dashboard(self):
        self.client.get(
            "/admin",
            name="Admin dashboard"
        )