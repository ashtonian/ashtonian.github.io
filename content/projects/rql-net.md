---
title: RQL.NET
weight: 10
group: earlier
stack: C# · .NET Standard 2.0
tagline: A resource query language for .NET web APIs, from user-submitted JSON to parameterized SQL.
summary: A resource query language for .NET web APIs. A client sends a filter, sort and page as JSON; RQL.NET validates it against a C# class and returns a parameterized SQL fragment to run with ADO.NET or Dapper. A port of Go's rql.
repo: https://github.com/ashtonian/RQL.NET
---

## What it solves

A CRUD API that takes one query parameter per field can't express a disjunction such as "done, or updated between two dates". Accepting a query language from clients instead means validating every field, operator and value before any of it reaches SQL. RQL.NET is that control point: it checks the filter against the target class by reflection, converts values to the field's type, and emits named parameters rather than interpolated values.

## Use it

From the repository's passing example test:

```csharp
public class Item
{
    public bool IsDone { get; set; }
    public DateTime UpdatedAt { get; set; }
}

var rqlExpression = new RqlExpression
{
    Filter = new Dictionary<string, object>()
    {
        ["isDone"] = true,
        ["$or"] = new List<object>()
        {
            new Dictionary<string, object>(){
                ["updatedAt"] = new Dictionary<string,object>(){
                    ["$lt"] = "2020/01/02",
                    ["$gt"] = 1577836800,
                }
            }
        },
    },
    Limit = 1000,
    Offset = 0,
    Sort = new List<string>() { "-updatedAt" },
};

var (result, errs) = RqlParser.Parse<Item>(rqlExpression);
// result.Filter: "IsDone = @isDone AND ( UpdatedAt < @updatedAt AND UpdatedAt > @updatedAt2 )"
// result.Sort:   "UpdatedAt DESC"
// result.Parameters: @isDone = true, @updatedAt = 2020-01-02, @updatedAt2 = 2020-01-01
```

`RqlParser.Parse<T>` also takes the same query as a JSON string. The caller writes the `SELECT` and passes `result.Parameters` to its command or to Dapper.

## Good at

- Exposing filters safely: only the class's fields, each value converted to its type, and every value a named parameter.
- Control per property: attributes rename a field or column, disallow operators, or exclude it from filtering or sorting.

## Not for

- New projects without care. It is a beta from 2020 targeting .NET Standard 2.0, and its own to-do list (stricter validation, typed errors, publishing) is unfinished.
