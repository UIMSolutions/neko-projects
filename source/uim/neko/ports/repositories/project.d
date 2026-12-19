module uim.neko.ports.repositories.project;

import uim.neko.domain;

/// Driven ports: projects, sprints, boards, epics
interface ProjectRepository
{
    Project[] projects();
    bool getProject(long id, out Project p);
    Project addProject(Project p);
    bool updateProject(Project p);
    bool removeProject(long id);
}

interface SprintRepository
{
    Sprint[] sprintsOf(long projectId);
    bool getSprint(long id, out Sprint s);
    Sprint addSprint(Sprint s);
    bool updateSprint(Sprint s);
}

interface BoardRepository
{
    Board[] boards();
    bool getBoard(long id, out Board b);
    Board addBoard(Board b);
    bool updateBoard(Board b);
    bool removeBoard(long id);
}

interface EpicRepository
{
    Epic[] epicsOf(long projectId);
    bool getEpic(long id, out Epic e);
    Epic addEpic(Epic e);
    bool updateEpic(Epic e);
    /// Removes the epic and clears the assignment of its issues
    bool removeEpic(long id);
}
