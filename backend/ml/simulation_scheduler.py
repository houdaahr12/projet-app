import os
from apscheduler.schedulers.background import BackgroundScheduler
from ml import simulator

JOB_ID = "sepsis-test-simulation"
_scheduler = BackgroundScheduler(timezone="UTC")


def start_scheduler():
    seconds = max(1, int(os.getenv("SIM_INTERVAL_SECONDS", "5")))
    if not _scheduler.running:
        _scheduler.start()
    _scheduler.add_job(
        simulator.tick,
        trigger="interval",
        seconds=seconds,
        id=JOB_ID,
        replace_existing=True,
        max_instances=1,
        coalesce=True,
    )
    print(f"[simulation] horloge activée : 1 heure de données toutes les {seconds} secondes")


def stop_scheduler():
    # On retire seulement le job : le scheduler reste vivant et peut reprendre.
    if _scheduler.running and _scheduler.get_job(JOB_ID):
        _scheduler.remove_job(JOB_ID)


def scheduler_running() -> bool:
    return _scheduler.running and _scheduler.get_job(JOB_ID) is not None