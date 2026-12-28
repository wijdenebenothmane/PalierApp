using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Palier.Infrastructure.Persistence.Migrations;

/// <inheritdoc />
public partial class _20261228141314_PlanMoves : Migration
{
    /// <inheritdoc />
    protected override void Up(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.CreateTable(
            name: "plan_moves",
            schema: "palier",
            columns: table => new
            {
                id = table.Column<Guid>(type: "uuid", nullable: false),
                plan_id = table.Column<Guid>(type: "uuid", nullable: false),
                date = table.Column<DateOnly>(type: "date", nullable: false),
                plan_day_id = table.Column<Guid>(type: "uuid", nullable: true),
                created_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: false),
                updated_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: true)
            },
            constraints: table =>
            {
                table.PrimaryKey("pk_plan_moves", x => x.id);
                table.ForeignKey(
                    name: "fk_plan_moves_plan_days_plan_day_id",
                    column: x => x.plan_day_id,
                    principalSchema: "palier",
                    principalTable: "plan_days",
                    principalColumn: "id",
                    onDelete: ReferentialAction.Cascade);
                table.ForeignKey(
                    name: "fk_plan_moves_plans_plan_id",
                    column: x => x.plan_id,
                    principalSchema: "palier",
                    principalTable: "plans",
                    principalColumn: "id",
                    onDelete: ReferentialAction.Cascade);
            });

        migrationBuilder.CreateIndex(
            name: "ix_plan_moves_plan_day_id",
            schema: "palier",
            table: "plan_moves",
            column: "plan_day_id");

        migrationBuilder.CreateIndex(
            name: "ix_plan_moves_plan_id_date",
            schema: "palier",
            table: "plan_moves",
            columns: new[] { "plan_id", "date" },
            unique: true);
    }

    /// <inheritdoc />
    protected override void Down(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.DropTable(
            name: "plan_moves",
            schema: "palier");
    }
}
