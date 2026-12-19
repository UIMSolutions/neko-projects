module uim.neko.application.dtos.dashboard;

struct Count { string label; int n; int done; int points; int donePoints; }

struct SprintStat
{
    long id;
    string name;
    string state;
    int issues;        // jemals im Sprint
    int doneIssues;
    int points;
    int donePoints;
}

struct Dashboard
{
    int total;
    int open;
    int done;
    int points;
    int donePoints;
    int unassigned;    // offene Issues ohne Bearbeiter
    int highOpen;      // offene Issues mit hoher Priorität
    Count[] byStatus;
    Count[] byType;
    Count[] byPriority;
    Count[] byAssignee;
    SprintStat[] sprints;
}

/// remaining = -1: Tag liegt in der Zukunft
struct BurnPoint { string day; int remaining; int total; double ideal; }   // total = Gesamtumfang des Tages

struct Burndown
{
    long sprintId;
    string name;
    string state;
    string start;
    string end;
    bool byPoints;
    int plannedDays;
    BurnPoint[] days;
}
