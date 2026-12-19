module uim.neko.application.services.epic;

import std.conv : to;
import uim.neko.domain;
import uim.neko.ports;

/// Epics of a project
class EpicService
{
    private EpicRepository epics;
    private ProjectRepository projects;

    this(EpicRepository e, ProjectRepository p) { epics = e; projects = p; }

    Epic[] list(long projectId) { return epics.epicsOf(projectId); }

    Epic get(long id)
    {
        Epic e;
        if (!epics.getEpic(id, e)) throw new NotFoundException("err.epic.notFound");
        return e;
    }

    Epic create(long projectId, Epic e)
    {
        Project p;
        if (!projects.getProject(projectId, p)) throw new NotFoundException("err.project.notFound");
        e.name = need(e.name, "field.name");
        e.projectId = projectId;
        e.color = epicColor(e.color);
        e.status = "open";
        auto saved = epics.addEpic(e);
        saved.key = p.key ~ "-E" ~ saved.id.to!string;
        epics.updateEpic(saved);
        return saved;
    }

    Epic update(long id, Epic patch)
    {
        auto cur = get(id);
        patch.name = need(patch.name, "field.name");
        patch.id = cur.id;
        patch.projectId = cur.projectId;
        patch.key = cur.key;
        patch.color = epicColor(patch.color);
        patch.status = patch.status == "done" ? "done" : "open";
        epics.updateEpic(patch);
        return patch;
    }

    void remove(long id)
    {
        if (!epics.removeEpic(id)) throw new NotFoundException("err.epic.notFound");
    }
}
