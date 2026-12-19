module uim.neko.domain.types.search;

/// Search query (across all projects, with optional filters)
struct SearchQuery
{
    string q;
    long projectId;     // 0 = all projects
    string type;        // "" = all
    string priority;
    string status;
    string assignee;
    bool inComments;
    int limit = 20;
}
