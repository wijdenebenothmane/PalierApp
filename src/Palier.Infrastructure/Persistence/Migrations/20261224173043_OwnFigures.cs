using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Palier.Infrastructure.Persistence.Migrations;

/// <inheritdoc />
public partial class _20261224173043_OwnFigures : Migration
{
    /// <inheritdoc />
    protected override void Up(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.AddColumn<string>(
            name: "figure_version",
            schema: "palier",
            table: "users",
            type: "character varying(16)",
            maxLength: 16,
            nullable: true);

        migrationBuilder.CreateTable(
            name: "figures",
            schema: "palier",
            columns: table => new
            {
                id = table.Column<Guid>(type: "uuid", nullable: false),
                user_id = table.Column<Guid>(type: "uuid", nullable: false),
                file = table.Column<byte[]>(type: "bytea", nullable: false),
                created_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: false),
                updated_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: true)
            },
            constraints: table =>
            {
                table.PrimaryKey("pk_figures", x => x.id);
                table.ForeignKey(
                    name: "fk_figures_users_user_id",
                    column: x => x.user_id,
                    principalSchema: "palier",
                    principalTable: "users",
                    principalColumn: "id",
                    onDelete: ReferentialAction.Cascade);
            });

        migrationBuilder.CreateIndex(
            name: "ix_figures_user_id",
            schema: "palier",
            table: "figures",
            column: "user_id",
            unique: true);
    }

    /// <inheritdoc />
    protected override void Down(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.DropTable(
            name: "figures",
            schema: "palier");

        migrationBuilder.DropColumn(
            name: "figure_version",
            schema: "palier",
            table: "users");
    }
}
