# University Portal

## About the Project

University Portal is a web application developed to make university work easier. It provides different dashboards for students, teachers, and administrators.

Users can log in and use the features available for their roles. The main goal of this project is to bring important university activities together in one place.

## Technologies Used

- Python
- Flask
- PostgreSQL
- SQLAlchemy
- HTML and CSS
- Bootstrap 5
- Docker and Docker Compose
- Nginx
- Gunicorn
- Locust
- Git and GitHub

## Main Features

- Login and registration
- Different dashboards for students, teachers, and administrators
- Student information management
- GPA calculation
- Semester tracking
- Assignment management
- Teacher grading system
- Email notifications about grade updates
- PostgreSQL database connection

## Project Structure

```text
University-Portal/
│
└── university_cabinet/
    ├── app.py
    ├── requirements.txt
    ├── Dockerfile
    ├── docker-compose.yml
    ├── nginx.conf
    ├── .env.example
    ├── scripts/
    ├── static/
    └── templates/
```

## How to Run the Project

### Requirements

- Python 3.12
- Docker Desktop
- PostgreSQL
- Git

### 1. Clone the repository

```bash
git clone https://github.com/withilq/University-Portal.git
cd University-Portal/university_cabinet
```

### 2. Set up environment variables

Create a `.env` file based on `.env.example`.

Add your own database and application settings. Do not upload your real `.env` file to GitHub.

### 3. Start the application

Make sure PostgreSQL is running, then use:

```bash
docker compose up -d --build
```

### 4. Check the containers

```bash
docker compose ps
```

### 5. Open the application

Go to:

```text
http://localhost
```

## Database Backup

PowerShell scripts are included to create and restore PostgreSQL backups.

To create a backup:

```powershell
.\scripts\backup.ps1
```

To restore a backup into a separate test database:

```powershell
.\scripts\restore.ps1 -BackupFile "path\to\backup.dump"
```

The restore script does not overwrite the production database.

## Performance Testing

Locust is used to test the application with different numbers of users.

It helps check:

- Response time
- Requests per second
- Failed requests
- Application performance under load

## Future Improvements

- Prometheus and Grafana monitoring
- Server and Docker container monitoring
- Automatic alerts
- Centralized logging
- CI/CD pipeline

## Author

Developed by İlqare(me) - [İlqare's GitHub](https://github.com/withilq)

GitHub: https://github.com/withilq/University-Portal
