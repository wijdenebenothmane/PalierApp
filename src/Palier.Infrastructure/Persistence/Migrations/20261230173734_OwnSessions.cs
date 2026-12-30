using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Palier.Infrastructure.Persistence.Migrations;

/// <inheritdoc />
public partial class _20261230173734_OwnSessions : Migration
{
    /// <inheritdoc />
    protected override void Up(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.DropIndex(
            name: "ix_plan_days_plan_id_weekday",
            schema: "palier",
            table: "plan_days");

        migrationBuilder.AddColumn<DateOnly>(
            name: "from",
            schema: "palier",
            table: "plan_days",
            type: "date",
            nullable: true);

        migrationBuilder.AddColumn<Guid>(
            name: "instead_of_id",
            schema: "palier",
            table: "plan_days",
            type: "uuid",
            nullable: true);

        migrationBuilder.AddColumn<bool>(
            name: "own",
            schema: "palier",
            table: "plan_days",
            type: "boolean",
            nullable: false,
            defaultValue: false);

        migrationBuilder.AddColumn<DateOnly>(
            name: "until",
            schema: "palier",
            table: "plan_days",
            type: "date",
            nullable: true);

        migrationBuilder.CreateIndex(
            name: "ix_plan_days_plan_id",
            schema: "palier",
            table: "plan_days",
            column: "plan_id");
    }

    /// <inheritdoc />
    protected override void Down(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.DropIndex(
            name: "ix_plan_days_plan_id",
            schema: "palier",
            table: "plan_days");

        migrationBuilder.DropColumn(
            name: "from",
            schema: "palier",
            table: "plan_days");

        migrationBuilder.DropColumn(
            name: "instead_of_id",
            schema: "palier",
            table: "plan_days");

        migrationBuilder.DropColumn(
            name: "own",
            schema: "palier",
            table: "plan_days");

        migrationBuilder.DropColumn(
            name: "until",
            schema: "palier",
            table: "plan_days");

        migrationBuilder.CreateIndex(
            name: "ix_plan_days_plan_id_weekday",
            schema: "palier",
            table: "plan_days",
            columns: new[] { "plan_id", "weekday" },
            unique: true);
    }
}
