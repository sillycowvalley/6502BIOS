namespace Hopper6502.Hopper.Compiler;

// The syntax tree the parser makes (Reggie-16's Hopper_Language.md §1, §3-§7).

/// <summary>
/// A type as written: a keyword or a name, an array suffix with an optional size; a list <c>&lt;T&gt;</c> is
/// the name "list" with its element's type.
/// </summary>
public sealed record TypeSyntax(string Name, SourcePlace Place, bool IsArray = false, Expr? Size = null, TypeSyntax? ListElement = null, TypeSyntax? DictionaryKey = null);

public abstract record Decl(SourcePlace Place, string Name);

public sealed record ConstDecl(SourcePlace Place, string Name, TypeSyntax Type, Expr Value) : Decl(Place, Name);

/// <summary>An enum or flags type: its members, each with its value written or not.</summary>
public sealed record EnumDecl(SourcePlace Place, string Name, bool IsFlags, List<(string Name, Expr? Value, SourcePlace Place)> Members)
    : Decl(Place, Name);

/// <summary>A record type: its members, each a type and a name.</summary>
public sealed record RecordDecl(SourcePlace Place, string Name, List<(TypeSyntax Type, string Name, SourcePlace Place)> Members)
    : Decl(Place, Name);

/// <summary>A delegate type: a method's signature (no result) or a function's.</summary>
public sealed record DelegateDecl(SourcePlace Place, string Name, TypeSyntax? Result, List<Param> Params) : Decl(Place, Name);

public sealed record GlobalDecl(SourcePlace Place, string Name, TypeSyntax Type, Expr? Init) : Decl(Place, Name);

public sealed record Param(string Name, TypeSyntax Type, bool IsRef, SourcePlace Place);

/// <summary>A method (no result) or a function; a <c>system;</c> body is a service.</summary>
public sealed record MethodDecl(SourcePlace Place, string Name, TypeSyntax? Result, List<Param> Params, BlockStmt? Body,
    bool IsSystem, bool IsEntry, bool IsProperty) : Decl(Place, Name)
{
    /// <summary>A property's set: a method of its own, after the get, taking <c>value</c>.</summary>
    public bool IsSetter { get; init; }
}

/// <summary>A file: a program or a unit, its uses and its declarations.</summary>
public sealed record FileSyntax(string Path, bool IsProgram, string Name, List<(string Path, SourcePlace Place)> Uses, List<Decl> Decls);

public abstract record Stmt(SourcePlace Place);

public sealed record BlockStmt(SourcePlace Place, List<Stmt> Statements) : Stmt(Place)
{
    /// <summary>The line of its closing brace.</summary>
    public int EndLine { get; init; }
}

public sealed record LocalStmt(SourcePlace Place, string Name, TypeSyntax Type, Expr? Init) : Stmt(Place);

public sealed record AssignStmt(SourcePlace Place, Expr Target, string Op, Expr Value) : Stmt(Place);

public sealed record IncDecStmt(SourcePlace Place, Expr Target, bool Increment) : Stmt(Place);

public sealed record CallStmt(SourcePlace Place, Expr Call) : Stmt(Place);

public sealed record DiscardStmt(SourcePlace Place, Expr Value) : Stmt(Place);

public sealed record IfStmt(SourcePlace Place, Expr Condition, BlockStmt Then, Stmt? Else) : Stmt(Place);

public sealed record WhileStmt(SourcePlace Place, Expr Condition, BlockStmt Body) : Stmt(Place);

public sealed record LoopStmt(SourcePlace Place, BlockStmt Body) : Stmt(Place);

public sealed record ForStmt(SourcePlace Place, Stmt? Init, Expr Condition, Stmt? Step, BlockStmt Body) : Stmt(Place);

/// <summary><c>foreach (var name in collection) { }</c>: a string's characters, an array's or a list's elements.</summary>
public sealed record ForeachStmt(SourcePlace Place, string Name, Expr Collection, BlockStmt Body) : Stmt(Place);

public sealed record SwitchCase(List<(Expr Low, Expr? High)> Labels, BlockStmt Body, SourcePlace Place);

public sealed record SwitchStmt(SourcePlace Place, Expr Value, List<SwitchCase> Cases, BlockStmt? Default) : Stmt(Place);

public sealed record BreakStmt(SourcePlace Place) : Stmt(Place);

public sealed record ContinueStmt(SourcePlace Place) : Stmt(Place);

public sealed record ReturnStmt(SourcePlace Place, Expr? Value) : Stmt(Place);

public abstract record Expr(SourcePlace Place);

public sealed record IntLiteral(SourcePlace Place, long Value) : Expr(Place);
/// <summary>A float literal: its IEEE single bits.</summary>
public sealed record FloatLiteral(SourcePlace Place, long Bits) : Expr(Place);

public sealed record CharLiteral(SourcePlace Place, int Value) : Expr(Place);

public sealed record StringLiteral(SourcePlace Place, string Value) : Expr(Place);

/// <summary>A constant's list of values: <c>const byte[] X = { 1, 2 };</c>, or a string's bytes, <c>const string S = { 0x41, 0x42 };</c>.</summary>
public sealed record ListLiteral(SourcePlace Place, List<Expr> Items) : Expr(Place);

public sealed record BoolLiteral(SourcePlace Place, bool Value) : Expr(Place);

/// <summary>A name: a local, a parameter, a global, a constant, a unit, a method.</summary>
public sealed record NameExpr(SourcePlace Place, string Name) : Expr(Place);

/// <summary><c>e.Name</c>: a unit's member, a property, or the receiver of a dot call.</summary>
public sealed record MemberExpr(SourcePlace Place, Expr Target, string Name) : Expr(Place);

public sealed record Argument(Expr Value, bool IsRef);

public sealed record CallExpr(SourcePlace Place, Expr Callee, List<Argument> Args) : Expr(Place);

/// <summary>A type keyword applied like a function: <c>byte(x)</c>.</summary>
public sealed record CastExpr(SourcePlace Place, string Type, Expr Value) : Expr(Place);
/// <summary>A type keyword used as a value (§3.9): <c>int</c>, <c>list</c>, <c>record</c>.</summary>
public sealed record TypeValueExpr(SourcePlace Place, string Type) : Expr(Place);
/// <summary><c>typeof(e)</c> (§6.10).</summary>
public sealed record TypeofExpr(SourcePlace Place, Expr Value) : Expr(Place);

public sealed record IndexExpr(SourcePlace Place, Expr Target, Expr Index) : Expr(Place);

public sealed record UnaryExpr(SourcePlace Place, string Op, Expr Operand) : Expr(Place);

public sealed record BinaryExpr(SourcePlace Place, string Op, Expr Left, Expr Right) : Expr(Place);

public sealed record ConditionalExpr(SourcePlace Place, Expr Condition, Expr WhenTrue, Expr WhenFalse) : Expr(Place);
