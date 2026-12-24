# Reflection

Bitey has no type registry and nothing that finds out about types while the program runs.
Derives write the code that tools, saves, and scripts need, and `@derive(bitey.Saved)` reaches every value of a world by its path.

```
just example reflection                 # list them
just example reflection serialization   # run one
```

| Example                  | What it shows                                                                                           |
| ------------------------ | ------------------------------------------------------------------------------------------------------- |
| `annotations`            | Notes on fields give labels, ranges, and units to a panel and to a console that keeps values in range   |
| `reflection`             | A derive reads any value of a world by its path, as text                                                |
| `dynamic_types`          | A patch names only the fields it changes and is checked against the real type                           |
| `function_reflection`    | A list of functions is called by name, with JSON, a line of text, or a script.                          |
| `generic_reflection`     | Every use of a generic component is a type and a path of its own                                        |
| `mutation_by_reflection` | A console writes and removes values by path, down to one entry of a map or list, and refuses wrong ones |
| `reflection_types`       | The kinds of places a world has, and how a tool handles each                                            |
| `serialization`          | A world becomes text and comes back the same, and broken text or a wrong number says where it is        |
| `type_data`              | A table from a component's path to what it can do                                                       |
